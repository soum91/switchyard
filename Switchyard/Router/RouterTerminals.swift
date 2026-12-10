import SwiftUI
import SwiftTerm
import Citadel
import NIOCore
import NIOSSH
import CryptoKit

struct RouterTerminals: View {
    let localHost: String
    @State private var tailscale = false
    @StateObject private var localSession = RouterShell()
    @StateObject private var tailSession = RouterShell()
    @AppStorage("terminal.localHost") private var savedLocal = ""
    @AppStorage("terminal.tailHost") private var savedTail = ""

    var body: some View {
        VStack {
            Picker("Connection", selection: $tailscale) {
                Text("Local").tag(false)
                Text("Tailscale").tag(true)
            }
            .pickerStyle(.segmented).padding(.horizontal)
            if tailscale {
                ShellPane(session: tailSession, address: $savedTail, fallback: "", remote: true)
            } else {
                ShellPane(session: localSession, address: $savedLocal,
                          fallback: URLComponents(string: "http://" + localHost)?.host ?? localHost, remote: false)
            }
        }
        .navigationTitle("Terminal")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ShellPane: View {
    @ObservedObject var session: RouterShell
    @Binding var address: String
    let fallback: String
    let remote: Bool
    @State private var password = ""
    @State private var user = "root"

    var body: some View {
        VStack {
            if session.active {
                HStack {
                    Text(session.label).font(.caption.monospaced()).lineLimit(1)
                    Spacer()
                    Button("Disconnect") { session.disconnect() }
                }.padding(.horizontal)
                if let fingerprint = session.fingerprint {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Trust this SSH host key?").font(.headline)
                        Text(fingerprint).font(.caption.monospaced()).textSelection(.enabled)
                        Button("Trust and connect") { session.answerTrust(true) }
                    }.padding()
                }
                TerminalSurface(session: session).id(ObjectIdentifier(session))
            } else {
                Form {
                    Section("SSH connection") {
                        TextField(remote ? "Tailscale IP or MagicDNS name" : fallback, text: $address)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .keyboardType(.URL)
                        TextField("SSH user", text: $user)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        SecureField("SSH password", text: $password)
                        Button("Connect") {
                            session.connect(host: host, user: user, password: password)
                            password = ""
                        }.disabled(host.isEmpty || user.isEmpty)
                    }
                    if let message = session.message { Text(message).textSelection(.enabled) }
                }
            }
        }
        .onDisappear { password = "" }
    }

    private var host: String {
        let value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? fallback : value
    }
}

private struct TerminalSurface: UIViewRepresentable {
    let session: RouterShell
    func makeUIView(context: Context) -> TerminalView { session.screen }
    func updateUIView(_ uiView: TerminalView, context: Context) {}
}

private struct HostVerifier: NIOSSHClientServerAuthenticationDelegate {
    let check: @MainActor @Sendable (String) async -> Bool
    func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>) {
        let parts = String(openSSHPublicKey: hostKey).split(separator: " ")
        guard parts.count >= 2, let bytes = Data(base64Encoded: String(parts[1])) else {
            validationCompletePromise.fail(InvalidKey())
            return
        }
        let digest = Data(SHA256.hash(data: bytes)).base64EncodedString().replacingOccurrences(of: "=", with: "")
        Task {
            if await check("SHA256:" + digest) { validationCompletePromise.succeed(()) }
            else { validationCompletePromise.fail(InvalidKey()) }
        }
    }
    struct InvalidKey: Error {}
}

@MainActor
private final class RouterShell: NSObject, ObservableObject, @preconcurrency TerminalViewDelegate {
    @Published var active = false
    @Published var label = ""
    @Published var message: String?
    @Published var fingerprint: String?
    private(set) var screen = TerminalView(frame: CGRect(x: 0, y: 0, width: 360, height: 420))
    private var generation = UUID()
    private var client: SSHClient?
    private var trust: CheckedContinuation<Bool, Never>?
    private var cols = 80
    private var rows = 24
    private enum Input { case bytes([UInt8]), resize(Int, Int) }
    private var input: AsyncStream<Input>.Continuation?

    func connect(host: String, user: String, password: String) {
        guard !active else { return }
        let id = UUID()
        generation = id
        message = nil
        label = "Connecting to " + host
        screen = TerminalView(frame: screen.bounds)
        screen.terminalDelegate = self
        active = true
        let pin = "terminal.hostkey." + host.lowercased()
        let verifier = HostVerifier { [weak self] value in
            guard let self, self.generation == id else { return false }
            if let stored = Vault.read(String.self, pin) {
                if stored == value { return true }
                self.message = "SSH host key changed for " + host + ". Connection blocked."
                return false
            }
            let approved = await withCheckedContinuation { continuation in
                self.trust = continuation
                self.fingerprint = value
            }
            guard approved, self.generation == id else { return false }
            Vault.write(value, pin)
            return Vault.read(String.self, pin) == value
        }
        Task {
            do {
                let ssh = try await SSHClient.connect(host: host,
                    authenticationMethod: .passwordBased(username: user, password: password),
                    hostKeyValidator: .custom(verifier), reconnect: .never, connectTimeout: .seconds(12))
                guard generation == id else { try? await ssh.close(); return }
                client = ssh
                let request = SSHChannelRequestEvent.PseudoTerminalRequest(wantReply: true, term: "xterm-256color",
                    terminalCharacterWidth: cols, terminalRowHeight: rows, terminalPixelWidth: 0,
                    terminalPixelHeight: 0, terminalModes: .init([:]))
                try await ssh.withPTY(request) { output, writer in
                    guard self.generation == id else { return }
                    let events = AsyncStream<Input>.makeStream()
                    self.input = events.continuation
                    self.label = user + "@" + host
                    self.screen.becomeFirstResponder()
                    events.continuation.yield(.resize(self.cols, self.rows))
                    let sender = Task {
                        do {
                            for await event in events.stream {
                                guard self.generation == id else { break }
                                switch event {
                                case .bytes(let data): try await writer.write(ByteBuffer(bytes: data))
                                case .resize(let c, let r): try await writer.changeSize(cols: c, rows: r, pixelWidth: 0, pixelHeight: 0)
                                }
                            }
                        } catch {
                            if self.generation == id { self.message = error.localizedDescription }
                            try? await ssh.close()
                        }
                    }
                    defer { events.continuation.finish(); sender.cancel() }
                    for try await piece in output {
                        guard self.generation == id else { break }
                        switch piece {
                        case .stdout(let data), .stderr(let data):
                            self.screen.feed(byteArray: Array(data.readableBytesView)[...])
                        }
                    }
                }
                if generation == id && message == nil { message = "SSH session ended." }
            } catch {
                if generation == id && message == nil { message = "SSH to " + host + " failed. " + error.localizedDescription }
            }
            if generation == id { disconnect() }
        }
    }

    func answerTrust(_ accept: Bool) {
        fingerprint = nil
        trust?.resume(returning: accept)
        trust = nil
    }

    func disconnect() {
        generation = UUID()
        answerTrust(false)
        input?.finish()
        input = nil
        let closing = client
        client = nil
        active = false
        Task { try? await closing?.close() }
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) { input?.yield(.bytes(Array(data))) }
    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        guard newCols > 0, newRows > 0 else { return }
        cols = newCols
        rows = newRows
        input?.yield(.resize(cols, rows))
    }
    func setTerminalTitle(source: TerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func scrolled(source: TerminalView, position: Double) {}
    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {}
    func clipboardCopy(source: TerminalView, content: Data) {}
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
}
