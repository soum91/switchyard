import SwiftUI

/// Counts bytes moving through URLSession tasks while a test runs.
private final class ByteMeter: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var received: Int64 = 0
    private var sent: Int64 = 0

    var down: Int64 { lock.lock(); defer { lock.unlock() }; return received }
    var up: Int64 { lock.lock(); defer { lock.unlock() }; return sent }

    /// HTTP status of the last download the server refused (429 rate limit, 403, ...), if any
    private var refusal: Int?
    var refused: Int? { lock.lock(); defer { lock.unlock() }; return refusal }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        // A refusal's error page used to be counted as test data, and each one restarted the next
        // request at once, so a rate-limited server read as 0.0 Mbps instead of "refused".
        if let h = response as? HTTPURLResponse, !(200..<300).contains(h.statusCode) {
            lock.lock(); refusal = h.statusCode; lock.unlock()
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock(); received += Int64(data.count); lock.unlock()
    }

    /// called when a download finishes, so another can start while the test is still running
    var onFinish: (@Sendable (URLSession) -> Void)?

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if task is URLSessionDataTask, !(task is URLSessionUploadTask), refused == nil { onFinish?(session) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        lock.lock(); sent += bytesSent; lock.unlock()
    }
}

struct SpeedResult: Equatable {
    var down: Double?
    var up: Double?
    var ping: Double?
    var note: String?
}

/// Speed test against Cloudflare's speed endpoints (the same servers speed.cloudflare.com uses).
enum PhoneSpeedTest {
    private static let base = "https://speed.cloudflare.com"

    /// Round trip of a tiny HTTP request, best of several on one connection. This is an HTTP request,
    /// not an ICMP ping, so it reads a few ms higher than the router's ping for the same path; the
    /// best of several leaves out moments when Wi-Fi power saving or the server is slow to answer.
    static func ping(_ address: String = base + "/__down?bytes=0", tries: Int = 10) async -> Double? {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 5
        cfg.httpMaximumConnectionsPerHost = 1
        let session = URLSession(configuration: cfg)
        defer { session.invalidateAndCancel() }
        var times: [Double] = []
        for _ in 0..<tries {
            guard let url = URL(string: address) else { break }
            let t0 = Date()
            if (try? await session.data(from: url)) != nil { times.append(Date().timeIntervalSince(t0) * 1000) }
        }
        // the first request also sets up the connection; the rest are round trips
        guard times.count > 1 else { return times.first }
        return times.dropFirst().min()
    }

    /// Mbit/s over `seconds`, with `streams` parallel connections; the first second is skipped as ramp-up.
    static func measure(upload: Bool, seconds: Double = 8, streams: Int = 4) async -> Double? {
        await measure(upload: upload, seconds: seconds, streams: streams,
                      down: base + "/__down?bytes=25000000", up: base + "/__up")
    }

    /// Servers for the phone's download test, tried in order until one answers: Cloudflare rate-limits
    /// after many runs in a day, so OVH's Canadian test file is the fallback.
    static let downloadServers: [(name: String, url: String)] = [
        ("Cloudflare", base + "/__down?bytes=25000000"),
        ("OVH Canada", "https://proof.ovh.ca/files/1Gb.dat"),
    ]

    /// Download Mbit/s from the first server that doesn't refuse, and a note naming the server used
    /// or why none worked.
    static func download(seconds: Double = 8, streams: Int = 4) async -> (Double?, String?) {
        var refusals: [String] = []
        for server in downloadServers {
            let (v, refused) = await measureDetailed(upload: false, seconds: seconds, streams: streams, down: server.url, up: "")
            if let v { return (v, refusals.isEmpty ? nil : refusals.joined(separator: "; ") + "; measured against \(server.name) instead.") }
            refusals.append(server.name + (refused.map { " refused the test (HTTP \($0))" } ?? " didn't send anything"))
        }
        return (nil, refusals.joined(separator: "; ") + ".")
    }

    /// The same measurement against any pair of URLs (the router's own test endpoint for Wi-Fi).
    static func measure(upload: Bool, seconds: Double, streams: Int, down: String, up: String) async -> Double? {
        await measureDetailed(upload: upload, seconds: seconds, streams: streams, down: down, up: up).0
    }

    private static func measureDetailed(upload: Bool, seconds: Double, streams: Int, down: String, up: String) async -> (Double?, Int?) {
        let meter = ByteMeter()
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 15
        cfg.httpMaximumConnectionsPerHost = streams
        let session = URLSession(configuration: cfg, delegate: meter, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let chunk = Data(count: 8_000_000)

        let deadline = Date().addingTimeInterval(seconds)
        var workers: [Task<Void, Never>] = []
        if upload {
            workers = (0..<streams).map { _ in
                Task {
                    while Date() < deadline && !Task.isCancelled {
                        guard let url = URL(string: up) else { return }
                        var req = URLRequest(url: url)
                        req.httpMethod = "POST"
                        _ = try? await session.upload(for: req, from: chunk)
                    }
                }
            }
        } else {
            // Plain data tasks: the async data(from:) call holds the bytes back until a request
            // finishes, so the delegate never sees them arrive and the count stayed at zero.
            guard let url = URL(string: down) else { return (nil, nil) }
            meter.onFinish = { s in if Date() < deadline { s.dataTask(with: url).resume() } }
            for _ in 0..<streams { session.dataTask(with: url).resume() }
        }
        try? await Task.sleep(for: .seconds(1))
        let start = upload ? meter.up : meter.down
        let t0 = Date()
        while Date() < deadline { try? await Task.sleep(for: .milliseconds(250)) }
        let end = upload ? meter.up : meter.down
        let span = Date().timeIntervalSince(t0)
        workers.forEach { $0.cancel() }
        session.invalidateAndCancel()
        // a server that refused part-way gives a partial, misleading number: report the refusal
        if let refused = meter.refused, !upload, end - start < 1_000_000 { return (nil, refused) }
        guard span > 0, end > start else { return (nil, meter.refused) }
        return (Double(end - start) * 8 / span / 1_000_000, nil)
    }
}

struct SpeedTestView: View {
    @ObservedObject var model: RouterModel
    @State private var phone = SpeedResult()
    @State private var router = SpeedResult()
    @State private var routerDev: String?
    @State private var phoneStage: String?
    @State private var routerBusy = false
    @State private var wifi = SpeedResult()
    @State private var wifiStage: String?

    var body: some View {
        List {
            Section {
                row("Download", phone.down.map(Self.mbps))
                row("Upload", phone.up.map(Self.mbps))
                row("Ping", phone.ping.map { String(format: "%.0f ms", $0) })
                Button {
                    Task { await runPhone() }
                } label: {
                    HStack {
                        Text(phoneStage ?? "Test this phone")
                        if phoneStage != nil { Spacer(); ProgressView() }
                    }
                }
                .disabled(busy)
                if let n = phone.note { Text(n).font(.footnote).foregroundStyle(.secondary) }
            } header: {
                Text("This phone")
            } footer: {
                Text("Everything between you and the internet: your Wi-Fi to the router, the router, and its internet source.")
            }

            Section {
                row("Download", wifi.down.map(Self.mbps))
                row("Upload", wifi.up.map(Self.mbps))
                row("Ping", wifi.ping.map { String(format: "%.0f ms", $0) })
                Button {
                    Task { await runWifi() }
                } label: {
                    HStack {
                        Text(wifiStage ?? "Test Wi-Fi to the router")
                        if wifiStage != nil { Spacer(); ProgressView() }
                    }
                }
                .disabled(busy)
                if let n = wifi.note { Text(n).font(.footnote).foregroundStyle(.secondary) }
            } header: {
                Text("Wi-Fi to the router")
            } footer: {
                Text("Only this phone and the ASUS: the router sends and receives the test data itself, so the internet isn't involved. If this is fast, the board and its Wi-Fi are fine.")
            }

            Section {
                row("Download", router.down.map(Self.mbps))
                row("Upload", router.up.map(Self.mbps))
                row("Ping", router.ping.map { String(format: "%.0f ms", $0) })
                if let d = routerDev { row("Through", d) }
                Button {
                    Task { await runRouter() }
                } label: {
                    HStack {
                        Text(routerBusy ? "Testing the router (about 25 s)…" : "Test the router's own internet")
                        if routerBusy { Spacer(); ProgressView() }
                    }
                }
                .disabled(busy)
                if let n = router.note { Text(n).font(.footnote).foregroundStyle(.secondary) }
            } header: {
                Text("The router")
            } footer: {
                Text("Measured on the router itself, so your phone's Wi-Fi isn't part of it.")
            }

            if let verdict { Section { Text(verdict) } header: { Text("What it means") } }
        }
        .navigationTitle("Speed test")
    }

    private var busy: Bool { phoneStage != nil || routerBusy || wifiStage != nil }

    private func runWifi() async {
        wifi = SpeedResult()
        guard let host = model.routerHost else {
            wifi.note = "This only works when the app talks to the router directly (not through Keystone)."
            return
        }
        let endpoint = "http://" + host + "/cgi-bin/switchyard-speed"
        wifiStage = "Measuring ping…"
        wifi.ping = await PhoneSpeedTest.ping(endpoint + "?mb=0")
        wifiStage = "Measuring download…"
        wifi.down = await PhoneSpeedTest.measure(upload: false, seconds: 6, streams: 3, down: endpoint + "?mb=100", up: endpoint)
        wifiStage = "Measuring upload…"
        wifi.up = await PhoneSpeedTest.measure(upload: true, seconds: 6, streams: 2, down: endpoint, up: endpoint)
        if wifi.down == nil && wifi.up == nil {
            wifi.note = "The router's test page didn't answer. Update the router plugin (router/install.sh) and try again."
        }
        wifiStage = nil
    }

    private var verdict: String? {
        if let w = wifi.down, w < 50 {
            return "Your phone only gets \(Self.mbps(w)) to the ASUS itself, with no internet involved. That's the Wi-Fi between you and the router: distance and walls, or a crowded band. Move closer or switch to the 5 GHz network to check."
        }
        guard let p = phone.down, let r = router.down else { return nil }
        if r < 5 { return "The router's own internet is slow, so the problem is upstream: the source it's connected to, or that source's internet." }
        if p < r * 0.4 { return "The router gets \(Self.mbps(r)) but this phone only \(Self.mbps(p)). The slowdown is between them: your Wi-Fi to the router, or how the router forwards traffic (Junction)." }
        return "The phone gets most of what the router gets. Your Wi-Fi and the router are fine; the limit is the internet source."
    }

    private func row(_ label: String, _ value: String?) -> some View {
        LabeledContent(label, value: value ?? "–").monospacedDigit()
    }

    static func mbps(_ v: Double) -> String {
        v >= 10 ? String(format: "%.0f Mbps", v) : String(format: "%.1f Mbps", v)
    }

    private func runPhone() async {
        phone = SpeedResult()
        phoneStage = "Measuring ping…"
        phone.ping = await PhoneSpeedTest.ping()
        phoneStage = "Measuring download…"
        let (down, downNote) = await PhoneSpeedTest.download()
        phone.down = down
        phone.note = downNote
        phoneStage = "Measuring upload…"
        phone.up = await PhoneSpeedTest.measure(upload: true, streams: 2)
        if phone.down == nil && phone.up == nil && phone.note == nil { phone.note = "Couldn't reach the test server. Is there internet?" }
        phoneStage = nil
    }

    private func runRouter() async {
        routerBusy = true
        router = SpeedResult(); routerDev = nil
        defer { routerBusy = false }
        do {
            let r = try await model.link.call("speedtest", [:], timeout: 55)
            if let e = r["error"] as? String { router.note = e; return }
            let bytes = (r["bytes"] as? NSNumber)?.doubleValue ?? 0
            let secs = (r["seconds"] as? NSNumber)?.doubleValue ?? 0
            if bytes > 0 && secs > 0 { router.down = bytes * 8 / secs / 1_000_000 }
            router.ping = (r["ping"] as? NSNumber)?.doubleValue
            let ub = (r["up_bytes"] as? NSNumber)?.doubleValue ?? 0
            let us = (r["up_seconds"] as? NSNumber)?.doubleValue ?? 0
            if ub > 0 && us > 0 { router.up = ub * 8 / us / 1_000_000 }
            else if let e = r["up_error"] as? String { router.note = "Upload test: " + e + "." }
            routerDev = r["dev"] as? String
        } catch {
            router.note = "The router didn't answer: \(error.localizedDescription). Update the router plugin if this says the method isn't found."
        }
    }
}
