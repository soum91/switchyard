import SwiftUI

// Junction on the router: several internet sources at once.

struct RUplinks: Decodable, Equatable {
    struct Link: Decodable, Equatable, Identifiable {
        var iface: String
        var name: String?
        var enabled: Int?
        var up: Int?
        var healthy: Bool?
        var dev: String?
        var ip: String?
        var gw: String?
        var ssid: String?
        var signal: Int?
        var rate: Int?
        var rtt: Double?
        var loss: Int?
        var weight: String?
        var share: Int?
        var reason: String?
        var anchor: Bool?
        var id: String { iface }
        var title: String { (name?.isEmpty == false ? name : nil) ?? ssid ?? iface }
    }
    struct Cfg: Decodable, Equatable, Identifiable {
        var sec: String
        var iface: String?
        var name: String?
        var weight: String?
        var enabled: Bool?
        var managed: Bool?
        var anchor: Bool?
        var id: String { sec }
    }
    struct Radio: Decodable, Equatable, Identifiable {
        var sec: String
        var band: String?
        var busy: String?
        var reserved: Bool?
        var id: String { sec }
        var bandLabel: String { band == "2g" ? "2.4 GHz" : band == "5g" ? "5 GHz" : band == "6g" ? "6 GHz" : sec }
    }
    var installed: Bool?
    var on: Bool?
    var enabled: Int?
    var mode: String?
    var active: String?
    var min_signal: Int?
    var auto_switch: Bool?
    var rollback: Bool?
    var parallel: Bool?
    var device_radio: String?
    var uplinks: [Link]?
    var cfg: [Cfg]?
    var radios: [Radio]?

    func cfg(for iface: String) -> Cfg? { cfg?.first { $0.iface == iface } }
}

struct SourcesView: View {
    @ObservedObject var model: RouterModel
    @State private var data: RUplinks?
    @State private var adding = false
    @State private var editing: RUplinks.Link?
    @State private var poll: Task<Void, Never>?
    @State private var signalDraft: Int?
    @State private var signalSend: Task<Void, Never>?

    var body: some View {
        List {
            if let d = data {
                if d.installed != true {
                    Section {
                        Text("Junction isn't on the router yet. It lets the router use several internet sources at once (one per radio) and drop the ones that go bad. Run this on the router over SSH:")
                            .font(.footnote)
                        JunctionInstall()
                    }
                } else {
                    overview(d)
                    Section {
                        ForEach(d.uplinks ?? []) { u in
                            Button { editing = u } label: { row(u, d) }.foregroundStyle(.primary)
                        }
                        Button { adding = true } label: { Label("Add a source", systemImage: "plus.circle") }
                    } header: {
                        Text("Sources")
                    } footer: {
                        Text("A radio is on one channel at a time. Sources whose networks share that channel run side by side; one on another channel is saved for later, and turning it on takes over the radio (the log says which channel was the problem). If the live one can't connect (90 s for a new source, 10 min for one that worked), the next saved source on that radio takes over. An anchored source is the main route whenever it works and is never replaced automatically. After any change, the old settings come back by themselves if none of your own Wi-Fi is up within 150 s.")
                    }
                    settings(d)
                }
            } else {
                ProgressView()
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Internet sources")
        .refreshable { await load() }
        .onAppear {
            poll?.cancel()
            poll = Task {
                while !Task.isCancelled {
                    await load()
                    try? await Task.sleep(for: .seconds(4))
                }
            }
        }
        .onDisappear { poll?.cancel() }
        .overlay(alignment: .bottom) { RouterToast(text: model.toast) }
        .sheet(isPresented: $adding) {
            AddSourceSheet(model: model, radios: data?.radios ?? []) { await load() }
        }
        .sheet(item: $editing) { u in
            SourceEditor(model: model, link: u, cfg: data?.cfg(for: u.iface), mode: data?.mode ?? "balance") { await load() }
        }
    }

    private func load() async {
        do {
            data = try decodeJSON(RUplinks.self, try await model.link.call("uplinks", [:], timeout: 10))
            if let draft = signalDraft, signalSend == nil, data?.min_signal == draft { signalDraft = nil }
        }
        catch { model.say(error.localizedDescription) }
    }

    private func overview(_ d: RUplinks) -> some View {
        Section {
            let healthy = (d.uplinks ?? []).filter { $0.healthy == true }.count
            let total = (d.uplinks ?? []).count
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.on == false ? "Off" : d.mode == "failover" ? "One source at a time" : "Using every working source")
                        .font(.headline)
                    Text(d.on == false ? "Traffic uses OpenWrt's normal routing." : "\(healthy) of \(total) working")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(get: { d.on != false }, set: { on in
                    Task { await model.run("jc", "uplink_set", ["on": on], done: on ? "Junction on." : "Junction off."); await load() }
                }))
                .labelsHidden()
            }
            if d.on != false, total > 0 {
                ShareBar(links: d.uplinks ?? [])
            }
            if d.rollback == true {
                Label("Checking the last change. If none of your own Wi-Fi comes back within 150 s, the router puts the old settings back.", systemImage: "arrow.uturn.backward.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ u: RUplinks.Link, _ d: RUplinks) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(u.enabled == 0 ? Color.secondary : u.healthy == true ? Theme.good : Theme.bad)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(u.title)
                    if d.cfg(for: u.iface)?.anchor == true {
                        Image(systemName: "anchor").font(.caption).foregroundStyle(Theme.accent).accessibilityLabel("Anchored")
                    }
                    if d.active == u.iface && d.on != false {
                        Text("MAIN").font(.caption2.weight(.bold)).foregroundStyle(Theme.accent)
                    }
                }
                Text(detail(u)).font(.caption).foregroundStyle(u.healthy == true || u.enabled == 0 ? .secondary : Theme.bad)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(u.share ?? 0)%").font(.headline.monospacedDigit())
                if u.signal != nil { SignalBars(bars: RFmt.bars(u.signal)) }
            }
        }
    }

    private func detail(_ u: RUplinks.Link) -> String {
        if u.enabled == 0 { return "Saved, not in use" }
        if u.healthy != true { return u.reason?.isEmpty == false ? u.reason! : "Down" }
        var p: [String] = []
        if let s = u.signal { p.append("\(s) dBm") }
        if let r = u.rate { p.append("\(r) Mbit/s") }
        if let t = u.rtt { p.append(String(format: "%.0f ms", t)) }
        if let l = u.loss, l > 0 { p.append("\(l)% loss") }
        return p.isEmpty ? (u.ip ?? "Working") : p.joined(separator: " · ")
    }

    private func saveSignal(_ value: Int, delayed: Bool = false) {
        signalDraft = value
        signalSend?.cancel()
        signalSend = Task {
            if delayed { try? await Task.sleep(for: .seconds(1.2)) }
            guard !Task.isCancelled else { return }
            let result = await model.run("jc", "uplink_set", ["min_signal": value],
                                         done: value == 0 ? "RSSI cutoff disabled. Weak sources stay eligible." : "Drop below \(value) dBm saved.")
            signalSend = nil
            if result == nil { signalDraft = nil }
            await load()
        }
    }

    private func settings(_ d: RUplinks) -> some View {
        Section {
            Picker("Mode", selection: Binding(get: { d.mode ?? "balance" }, set: { m in
                Task { await model.run("jc", "uplink_set", ["mode": m], done: m == "balance" ? "Spreading over every source." : "One source at a time."); await load() }
            })) {
                Text("Spread").tag("balance")
                Text("Failover").tag("failover")
            }
            .pickerStyle(.segmented)
            Toggle(isOn: Binding(get: { (signalDraft ?? d.min_signal ?? -82) != 0 }, set: { on in
                saveSignal(on ? -82 : 0)
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Drop sources for weak signal")
                    Text("Off keeps weak sources eligible. Internet loss and link-failure checks still apply.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.disabled(model.busy.contains("jc"))
            if (signalDraft ?? d.min_signal ?? -82) != 0 {
                Stepper(value: Binding(get: { signalDraft ?? d.min_signal ?? -82 }, set: { v in
                    saveSignal(v, delayed: true)
                }), in: -120 ... -40, step: 1) {
                    HStack {
                        Text("Drop below")
                        Spacer()
                        Text("\(signalDraft ?? d.min_signal ?? -82) dBm").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                .disabled(model.busy.contains("jc"))
            }
            if let r24 = d.radios?.first(where: { $0.band == "2g" }) {
                Toggle(isOn: Binding(get: { d.device_radio == r24.sec }, set: { on in
                    Task {
                        await model.run("jc", "uplink_set", ["device_radio": on ? r24.sec : ""],
                                        done: on ? "2.4 GHz is for your devices only. Sources on it were switched off and saved." : "Sources can use 2.4 GHz again.")
                        await load()
                    }
                })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Keep 2.4 GHz for your devices")
                        Text("No sources on it, so a weak upstream can't eat your devices' airtime").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Toggle(isOn: Binding(get: { d.parallel != false }, set: { on in
                Task { await model.run("jc", "uplink_set", ["parallel": on], done: on ? "Sources on the same channel run side by side." : "One live source per radio."); await load() }
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sources side by side")
                    Text("Several live sources on one radio, when their networks share a channel").font(.caption).foregroundStyle(.secondary)
                }
            }
            Toggle(isOn: Binding(get: { d.auto_switch != false }, set: { on in
                Task { await model.run("jc", "uplink_set", ["auto_switch": on], done: on ? "Saved sources take over automatically." : "Saved sources only switch when you do it."); await load() }
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Switch to a saved source")
                    Text("When a radio's live source can't connect").font(.caption).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Settings")
        } footer: {
            Text("Spread: each device and site pair sticks to one source, so logins and streams don't break, and the rest is spread by weight. One download still uses one source; several at once add up. Failover: everything uses the top working source. Anchored sources are never dropped for weak signal. A radio is on one channel at a time, so side-by-side sources share its airtime: they add up when the internet behind them is the limit, not the Wi-Fi.")
        }
    }
}

struct ShareBar: View {
    let links: [RUplinks.Link]
    private static let colors: [Color] = [Theme.accent, Color(red: 0.4, green: 0.6, blue: 1), .orange, .pink]

    var body: some View {
        GeometryReader { g in
            HStack(spacing: 2) {
                ForEach(Array(links.enumerated()), id: \.offset) { pair in
                    let i = pair.offset
                    let share = CGFloat(pair.element.share ?? 0) / 100
                    if share > 0 {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Self.colors[i % Self.colors.count])
                            .frame(width: max(0, g.size.width * share - 2))
                    }
                }
            }
        }
        .frame(height: 10)
        .padding(.vertical, 4)
    }
}

struct SourceEditor: View {
    @ObservedObject var model: RouterModel
    let link: RUplinks.Link
    let cfg: RUplinks.Cfg?
    let mode: String
    let done: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var auto = true
    @State private var weight = 50.0
    @State private var enabled = true
    @State private var anchor = false
    @State private var confirmRemove = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    Toggle("Use this source", isOn: $enabled)
                    Toggle("Anchor", isOn: $anchor)
                } footer: {
                    Text(anchor
                         ? "Anchored: the router's main route whenever it works, never dropped for weak signal and never replaced by a saved source. It's only switched off if it's been down 10 minutes and none of your own Wi-Fi is up."
                         : "Turning on a saved source takes over its radio; the source that was live there is kept as a saved one.")
                }
                if mode == "balance" {
                    Section {
                        Toggle("Automatic weight", isOn: $auto)
                        if !auto {
                            HStack {
                                Slider(value: $weight, in: 1 ... 100, step: 1)
                                Text("\(Int(weight))").monospacedDigit().frame(width: 36)
                            }
                        }
                    } footer: {
                        Text("Shares are worked out between the working sources, e.g. 70 and 30. Automatic follows each link's signal strength and packet loss.")
                    }
                } else {
                    Section {
                        Button("Make this the first choice") { save(first: true) }
                    }
                }
                Section("Now") {
                    LabeledContent("State", value: link.healthy == true ? "Working" : (link.reason ?? "Down"))
                    if let s = link.ssid { LabeledContent("Network", value: s) }
                    if let s = link.signal { LabeledContent("Signal", value: "\(s) dBm") }
                    if let r = link.rate { LabeledContent("Link rate", value: "\(r) Mbit/s") }
                    if let ip = link.ip { LabeledContent("Address", value: ip) }
                    if let gw = link.gw { LabeledContent("Gateway", value: gw) }
                    LabeledContent("Interface", value: link.iface)
                }
                Section {
                    Button(cfg?.managed == true ? "Remove and disconnect" : "Remove from Junction", role: .destructive) { confirmRemove = true }
                } footer: {
                    if cfg?.managed != true {
                        Text("This connection was set up outside Junction, so removing it here only stops Junction using it; the Wi-Fi link itself stays.")
                    }
                }
            }
            .navigationTitle(link.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save(first: false) } }
            }
            .onAppear {
                name = cfg?.name ?? link.title
                enabled = cfg?.enabled != false
                anchor = cfg?.anchor == true
                if let w = cfg?.weight, let n = Double(w) { auto = false; weight = n } else { auto = true }
            }
            .confirmationDialog("Remove \(link.title)?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    Task {
                        await model.run("jc", "uplink_remove", ["iface": link.iface], done: "Removed \(link.title).")
                        await done()
                        dismiss()
                    }
                }
            }
        }
    }

    private func save(first: Bool) {
        guard let sec = cfg?.sec else { dismiss(); return }
        var args: [String: Any] = ["sec": sec, "name": name, "enabled": enabled, "anchor": anchor, "weight": auto ? "auto" : String(Int(weight))]
        if first { args["first"] = true }
        Task {
            await model.run("jc", "uplink_set", args, done: "Saved.")
            await done()
            dismiss()
        }
    }
}

struct AddSourceSheet: View {
    @ObservedObject var model: RouterModel
    let radios: [RUplinks.Radio]
    let done: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var radio = ""
    @State private var scan: [RScan.Net] = []
    @State private var scanning = false
    @State private var ssid = ""
    @State private var key = ""
    @State private var name = ""
    @State private var saving = false

    private var usable: [RUplinks.Radio] { radios.filter { $0.reserved != true } }
    private var free: [RUplinks.Radio] { usable.filter { $0.busy == nil } }
    private var selectedIsFree: Bool { free.contains { $0.sec == radio } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Radio", selection: $radio) {
                        ForEach(usable) { r in
                            Text(r.bandLabel + (r.busy == nil ? "" : " (in use)")).tag(r.sec)
                        }
                    }
                    if !selectedIsFree && !radio.isEmpty {
                        Text("This radio already has a live source. If this network is on the same channel, both run side by side. Otherwise it's saved for later: turn it on from its row to switch, or let it take over if the live one fails.")
                            .font(.footnote)
                    }
                    ForEach(radios.filter { $0.reserved == true }) { r in
                        LabeledContent(r.bandLabel, value: "kept for your devices")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(radios.filter { $0.busy != nil }) { r in
                        LabeledContent(r.bandLabel, value: "taken by \(r.busy ?? "an upstream")")
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Scan either radio. Scans on a radio with a live source may briefly affect traffic.")
                }
                Section {
                    Button {
                        Task { await runScan() }
                    } label: {
                        HStack { Text(scanning ? "Scanning…" : "Scan for networks"); if scanning { Spacer(); ProgressView() } }
                    }
                    .disabled(scanning || radio.isEmpty)
                    ForEach(scan.filter { ($0.s ?? "").isEmpty == false }) { n in
                        Button {
                            ssid = n.s ?? ""
                            if name.isEmpty { name = ssid }
                        } label: {
                            HStack {
                                Text(n.s ?? "").foregroundStyle(.primary)
                                if ssid == n.s { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                                Spacer()
                                Text([n.c.map { "ch \($0)" }, n.g.map { "\($0) dBm" }].compactMap { $0 }.joined(separator: "  ")).font(.caption).foregroundStyle(.secondary)
                                SignalBars(bars: RFmt.bars(n.g))
                            }
                        }
                    }
                } header: { Text("Network") }
                Section {
                    TextField("Network name", text: $ssid).autocorrectionDisabled().textInputAutocapitalization(.never)
                    SecureField("Password (blank if open)", text: $key)
                    TextField("What to call it", text: $name)
                }
            }
            .navigationTitle("Add a source")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else {
                        Button(selectedIsFree ? "Connect" : "Add") { Task { await add() } }
                            .disabled(radio.isEmpty || ssid.isEmpty || (!key.isEmpty && key.count < 8))
                    }
                }
            }
            .onAppear { if radio.isEmpty { radio = free.first?.sec ?? usable.first?.sec ?? "" } }
            .onChange(of: radio) { _, _ in scan = [] }
        }
    }

    private func runScan() async {
        scanning = true
        let requestedRadio = radio
        scan = []
        defer { scanning = false }
        if let o = await model.run("scan-" + requestedRadio, "scan", ["radio": requestedRadio], timeout: 20),
           let s = try? decodeJSON(RScan.self, o), radio == requestedRadio {
            scan = s.nets ?? []
        }
    }

    private func add() async {
        saving = true
        defer { saving = false }
        let r = await model.run("jc", "uplink_add", ["radio": radio, "ssid": ssid, "key": key, "name": name.isEmpty ? ssid : name],
                                done: selectedIsFree ? "Connecting to \(ssid). Your Wi-Fi on that band restarts for a few seconds." : "Added \(ssid). It runs side by side if it's on the same channel, otherwise it's saved for later.", timeout: 15)
        if r != nil {
            await done()
            dismiss()
        }
    }
}

struct JunctionInstall: View {
    static let command = "wget -qO- https://raw.githubusercontent.com/soum91/switchyard/main/packages/luci-app-junction/install.sh | sh"
    @State private var copied = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Self.command)
                .font(.caption.monospaced())
                .textSelection(.enabled)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
            Button {
                UIPasteboard.general.string = Self.command
                copied = true
            } label: {
                Label(copied ? "Copied" : "Copy command", systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(.bordered)
        }
    }
}
