import SwiftUI
import SwiftTerm
import Citadel
import NIOCore
import NIOSSH
import CryptoKit

/// A saved SSH host. The password isn't stored here: it lives in the Keychain under "terminal.pass.<id>".
struct SSHHost: Codable, Identifiable, Equatable {
    var id = UUID()
    var label: String
    var address: String
    var port: Int = 22
    var user: String = "root"
    var remember: Bool = true
    var passKey: String { "terminal.pass." + id.uuidString }
    var title: String { label.trimmingCharacters(in: .whitespaces).isEmpty ? address : label }
}

@MainActor
final class HostBook: ObservableObject {
    private static let key = "terminal.hosts"
    @Published var hosts: [SSHHost] { didSet { save() } }
    // not @Published: rows observe their own session, and this fills in lazily while views render
    private(set) var sessions: [UUID: RouterShell] = [:]

    init(localHost: String) {
        if let d = UserDefaults.standard.data(forKey: Self.key), let h = try? JSONDecoder().decode([SSHHost].self, from: d) {
            hosts = h
        } else {
            // first run: the router at home and over Tailscale, plus whatever the old screen had saved
            let local = UserDefaults.standard.string(forKey: "terminal.localHost").flatMap { $0.isEmpty ? nil : $0 } ?? localHost
            let tail = UserDefaults.standard.string(forKey: "terminal.tailHost").flatMap { $0.isEmpty ? nil : $0 } ?? "100.88.86.39"
            hosts = [SSHHost(label: "Router", address: local), SSHHost(label: "Router (Tailscale)", address: tail)]
        }
    }

    private func save() {
        if let d = try? JSONEncoder().encode(hosts) { UserDefaults.standard.set(d, forKey: Self.key) }
    }

    func session(_ h: SSHHost) -> RouterShell {
        if let s = sessions[h.id] { return s }
        let s = RouterShell()
        sessions[h.id] = s
        return s
    }

    func remove(_ h: SSHHost) {
        sessions[h.id]?.disconnect()
        sessions[h.id] = nil
        Vault.write(String?.none, h.passKey)
        Vault.write(String?.none, "terminal.hostkey." + h.address.lowercased() + (h.port == 22 ? "" : ":\(h.port)"))
        hosts.removeAll { $0.id == h.id }
    }

    func connect(_ h: SSHHost, password: String? = nil) {
        let s = session(h)
        guard !s.active else { return }
        let pass = password ?? Vault.read(String.self, h.passKey) ?? ""
        s.connect(host: h.address, port: h.port, user: h.user, password: pass) { ok in
            // kept in the Keychain only after the router accepted it; dropped if it's rejected
            if ok && h.remember { Vault.write(pass, h.passKey) }
            if !ok { Vault.write(String?.none, h.passKey) }
        }
    }
}

struct RouterTerminals: View {
    @StateObject private var book: HostBook
    @State private var editing: SSHHost?
    @State private var adding = false
    @State private var search = ""

    init(localHost: String) {
        _book = StateObject(wrappedValue: HostBook(localHost: URLComponents(string: "http://" + localHost)?.host ?? localHost))
    }

    private var shown: [SSHHost] {
        search.isEmpty ? book.hosts : book.hosts.filter {
            $0.title.localizedCaseInsensitiveContains(search) || $0.address.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        List {
            Section {
                ForEach(shown) { h in
                    NavigationLink { HostScreen(book: book, host: h, session: book.session(h)) } label: {
                        HostRow(host: h, session: book.session(h))
                    }
                    .swipeActions {
                        Button(role: .destructive) { book.remove(h) } label: { Label("Delete", systemImage: "trash") }
                        Button { editing = h } label: { Label("Edit", systemImage: "pencil") }.tint(.gray)
                    }
                    .contextMenu {
                        Button { editing = h } label: { Label("Edit", systemImage: "pencil") }
                        if book.session(h).active {
                            Button { book.session(h).disconnect() } label: { Label("Disconnect", systemImage: "xmark.circle") }
                        }
                        Button(role: .destructive) { book.remove(h) } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            } footer: {
                Text("Tap a host to connect. Away from home, turn Tailscale on and use the Tailscale host. Passwords are kept in this phone's Keychain once the router accepts them.")
            }
        }
        .searchable(text: $search)
        .navigationTitle("Hosts")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Add host")
            }
        }
        .sheet(isPresented: $adding) {
            HostEditor(host: SSHHost(label: "", address: "")) { h, pass in
                book.hosts.append(h)
                if let pass, !pass.isEmpty, h.remember { Vault.write(pass, h.passKey) }
            }
        }
        .sheet(item: $editing) { h in
            HostEditor(host: h) { new, pass in
                if let i = book.hosts.firstIndex(where: { $0.id == new.id }) { book.hosts[i] = new }
                if !new.remember { Vault.write(String?.none, new.passKey) }
                else if let pass, !pass.isEmpty { Vault.write(pass, new.passKey) }
            }
        }
    }
}

private struct HostRow: View {
    let host: SSHHost
    @ObservedObject var session: RouterShell

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "server.rack")
                .font(.title3).foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.accent.opacity(0.35)))
            VStack(alignment: .leading, spacing: 2) {
                Text(host.title).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(session.active ? Theme.accent : .secondary).lineLimit(1)
            }
            Spacer()
            if !session.active, session.message != nil, session.failed {
                Image(systemName: "exclamationmark.circle").foregroundStyle(.red).accessibilityLabel("Last connection failed")
            }
        }
    }

    private var subtitle: String {
        if session.active { return session.label.hasPrefix("Connecting") ? "Connecting…" : "Connected" }
        return "ssh, " + host.user + (host.label.isEmpty ? "" : " · " + host.address)
    }
}

private struct HostScreen: View {
    @ObservedObject var book: HostBook
    let host: SSHHost
    @ObservedObject var session: RouterShell
    @State private var password = ""
    @State private var editing = false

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
                        HStack {
                            Button("Trust and connect") { session.answerTrust(true) }.buttonStyle(.borderedProminent)
                            Button("Cancel", role: .cancel) { session.disconnect() }
                        }
                    }.padding()
                }
                TerminalSurface(session: session).id(ObjectIdentifier(session))
            } else {
                Form {
                    Section {
                        LabeledContent("Address", value: host.address + (host.port == 22 ? "" : ":\(host.port)"))
                        LabeledContent("User", value: host.user)
                        if needsPassword {
                            SecureField("SSH password", text: $password)
                        }
                        Button("Connect") {
                            book.connect(current, password: needsPassword ? password : nil)
                            if !current.remember { password = "" }
                        }
                        .disabled(needsPassword && password.isEmpty)
                    } footer: {
                        Text(current.remember ? "The password is kept in this phone's Keychain once the router accepts it." : "The password isn't kept for this host.")
                    }
                    if let message = session.message { Text(message).textSelection(.enabled) }
                }
            }
        }
        .navigationTitle(current.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { editing = true }.disabled(session.active)
            }
        }
        .sheet(isPresented: $editing) {
            HostEditor(host: current) { new, pass in
                if let i = book.hosts.firstIndex(where: { $0.id == new.id }) { book.hosts[i] = new }
                if !new.remember { Vault.write(String?.none, new.passKey) }
                else if let pass, !pass.isEmpty { Vault.write(pass, new.passKey) }
            }
        }
        .onAppear {
            // a saved password connects straight away, like tapping a host in Termius
            if !session.active && !needsPassword && session.message == nil { book.connect(current) }
        }
    }

    private var current: SSHHost { book.hosts.first { $0.id == host.id } ?? host }
    private var needsPassword: Bool { Vault.read(String.self, current.passKey) == nil }
}

private struct HostEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var host: SSHHost
    let save: (SSHHost, String?) -> Void
    @State private var password = ""
    @State private var port = "22"

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name (optional)", text: $host.label)
                    TextField("Address (IP or name)", text: $host.address)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    TextField("Port", text: $port).keyboardType(.numberPad)
                    TextField("User", text: $host.user)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section {
                    SecureField(Vault.read(String.self, host.passKey) == nil ? "Password" : "Password (saved; type to change)", text: $password)
                    Toggle("Remember password", isOn: $host.remember)
                } footer: {
                    Text("Kept in this phone's Keychain, never in the app's settings.")
                }
            }
            .navigationTitle(host.address.isEmpty ? "New host" : host.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        host.address = host.address.trimmingCharacters(in: .whitespacesAndNewlines)
                        host.user = host.user.trimmingCharacters(in: .whitespacesAndNewlines)
                        host.port = Int(port).map { min(max($0, 1), 65535) } ?? 22
                        save(host, password.isEmpty ? nil : password)
                        dismiss()
                    }
                    .disabled(host.address.trimmingCharacters(in: .whitespaces).isEmpty || host.user.isEmpty)
                }
            }
            .onAppear { port = String(host.port) }
        }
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
final class RouterShell: NSObject, ObservableObject, @preconcurrency TerminalViewDelegate {
    @Published var active = false
    @Published var label = ""
    @Published var message: String?
    @Published var fingerprint: String?
    @Published var failed = false
    // One terminal view for the life of the session. Swapping in a new view on every connect left
    // SwiftUI showing a stale one, and a see-through view redraws new lines over old ones.
    let screen: TerminalView = {
        let v = TerminalView(frame: CGRect(x: 0, y: 0, width: 360, height: 420))
        v.nativeBackgroundColor = .black
        v.nativeForegroundColor = UIColor(red: 0.55, green: 0.9, blue: 0.6, alpha: 1)
        v.backgroundColor = .black
        v.isOpaque = true
        v.clearsContextBeforeDrawing = true
        v.font = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        return v
    }()

    override init() {
        super.init()
        screen.terminalDelegate = self
    }
    private var generation = UUID()
    private var client: SSHClient?
    private var trust: CheckedContinuation<Bool, Never>?
    private var cols = 80
    private var rows = 24
    private enum Input { case bytes([UInt8]), resize(Int, Int) }
    private var input: AsyncStream<Input>.Continuation?

    func connect(host: String, port: Int = 22, user: String, password: String, authenticated: @escaping @MainActor (Bool) -> Void = { _ in }) {
        guard !active else { return }
        let id = UUID()
        generation = id
        message = nil
        failed = false
        label = "Connecting to " + host
        screen.getTerminal().resetToInitialState()
        screen.setNeedsDisplay()
        active = true
        let pin = "terminal.hostkey." + host.lowercased() + (port == 22 ? "" : ":\(port)")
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
                let ssh = try await SSHClient.connect(host: host, port: port,
                    authenticationMethod: .passwordBased(username: user, password: password),
                    hostKeyValidator: .custom(verifier), reconnect: .never,
                    // OpenWrt's Dropbear offers aes-ctr, DH group 14 and RSA host keys, which SwiftNIO SSH
                    // doesn't enable by default; without these the key exchange fails.
                    algorithms: .all, connectTimeout: .seconds(12))
                authenticated(true)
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
                let detail = String(describing: error)
                let auth = detail.localizedCaseInsensitiveContains("authentication")
                if auth { authenticated(false) }
                if generation == id { failed = true }
                if generation == id && message == nil {
                    if auth {
                        message = "The router refused the user or password for " + host + "."
                    } else if detail.localizedCaseInsensitiveContains("timeout") || detail.localizedCaseInsensitiveContains("timedOut") {
                        message = "SSH to " + host + " timed out. Check that you're on its network, or that Tailscale is on."
                    } else if detail.localizedCaseInsensitiveContains("refused") {
                        message = "SSH to " + host + " was refused. Is the SSH server (dropbear) running on the router?"
                    } else {
                        message = "SSH to " + host + " failed: " + detail
                    }
                }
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
