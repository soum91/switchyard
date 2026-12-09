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
        var rotate: Bool?
        var id: String { sec }
    }
    struct Radio: Decodable, Equatable, Identifiable {
        var sec: String
        var band: String?
        var busy: String?
        var id: String { sec }
        var bandLabel: String { band == "2g" ? "2.4 GHz" : band == "5g" ? "5 GHz" : band == "6g" ? "6 GHz" : sec }
    }
    var installed: Bool?
    var on: Bool?
    var enabled: Int?
    var mode: String?
    var active: String?
    var min_signal: Int?
    var rotation_mode: String?
    var speed_min: Int?
    var speed_interval: Int?
    var speed_probe: Bool?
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
    @State private var loadError: String?

    var body: some View {
        List {
            if let loadError {
                Section {
                    Text("Source status could not be refreshed. Displayed values may be stale.")
                        .foregroundStyle(.orange)
                    Text(loadError).font(.footnote)
                    Button("Retry") { Task { await load() } }
                }
            }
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
                        Text("One active upstream per radio. Anchors stay fixed; saved profiles can be edited or removed while inactive.")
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
                    try? await Task.sleep(for: .seconds(8))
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
            loadError = nil
        } catch is CancellationError {
            return
        } catch { loadError = error.localizedDescription }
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
                        Image(systemName: "anchor").foregroundStyle(Theme.accent).accessibilityLabel("Anchored")
                    } else if d.cfg(for: u.iface)?.rotate == true {
                        Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Theme.accent).accessibilityLabel("Auto rotation")
                    }
                    if d.active == u.iface && d.on != false {
                        Text("MAIN").font(.caption2.weight(.bold)).foregroundStyle(Theme.accent)
                    }
                }
                Text(u.enabled == 0 && d.cfg(for: u.iface)?.rotate == true ? "Rotation standby" : detail(u)).font(.caption).foregroundStyle(u.healthy == true || u.enabled == 0 ? .secondary : Theme.bad)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(u.share ?? 0)%").font(.headline.monospacedDigit())
                if u.signal != nil { SignalBars(bars: RFmt.bars(u.signal)) }
            }
        }
    }

    private func detail(_ u: RUplinks.Link) -> String {
        if u.enabled == 0 { return "Off" }
        if u.healthy != true { return u.reason?.isEmpty == false ? u.reason! : "Down" }
        var p: [String] = []
        if let s = u.signal { p.append("\(s) dBm") }
        if let r = u.rate { p.append("\(r) Mbit/s") }
        if let t = u.rtt { p.append(String(format: "%.0f ms", t)) }
        if let l = u.loss, l > 0 { p.append("\(l)% loss") }
        return p.isEmpty ? (u.ip ?? "Working") : p.joined(separator: " · ")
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
            if d.rotation_mode != nil {
                Picker("Rotation trigger", selection: Binding(get: { d.rotation_mode ?? "off" }, set: { value in
                    Task { await model.run("rotation", "uplink_set", ["rotation_mode": value], done: "Rotation trigger saved."); await load() }
                })) {
                    Text("Disabled").tag("off")
                    Text("Failure only").tag("failure")
                    Text("Low speed or failure").tag("speed")
                    Text("Fully automatic").tag("auto")
                }
                if d.rotation_mode == "speed" {
                    Stepper("Minimum download: \(d.speed_min ?? 10) Mbps", value: Binding(get: { d.speed_min ?? 10 }, set: { value in
                        Task { await model.run("rotation", "uplink_set", ["speed_min": value]); await load() }
                    }), in: 1...500)
                    Picker("Speed check interval", selection: Binding(get: { d.speed_interval ?? 300 }, set: { value in
                        Task { await model.run("rotation", "uplink_set", ["speed_interval": value]); await load() }
                    })) {
                        Text("1 min").tag(60)
                        Text("5 min").tag(300)
                        Text("10 min").tag(600)
                        Text("30 min").tag(1800)
                        Text("60 min").tag(3600)
                    }
                    Text("Two low HTTPS download measurements trigger a trial. Each probe transfers up to 2 MB. Anchored radios are excluded.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if d.speed_probe != true {
                        Text("curl is missing on the router. Install curl to enable speed checks; failure detection still works.")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                }
            } else {
                Text("Update router RPC to v15 for global rotation controls.").font(.footnote).foregroundStyle(.secondary)
            }
            Stepper(value: Binding(get: { d.min_signal ?? -82 }, set: { v in
                data?.min_signal = v
                Task { await model.run("jc", "uplink_set", ["min_signal": v]) }
            }), in: -95 ... -60, step: 1) {
                HStack {
                    Text("Drop below")
                    Spacer()
                    Text("\(d.min_signal ?? -82) dBm").foregroundStyle(.secondary).monospacedDigit()
                }
            }
        } header: {
            Text("Settings")
        } footer: {
            Text("Spread: each device and site pair sticks to one source, so logins and streams don't break, and the rest is spread by weight. One download still uses one source; several at once add up. Failover: everything uses the top working source.")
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
    @State private var rotate = false
    @State private var confirmRemove = false
    @State private var saving = false
    @State private var formError: String?

    var body: some View {
        NavigationStack {
            Form {
                if let formError {
                    Section { Text(formError).foregroundStyle(.red) }
                }
                Section {
                    TextField("Name", text: $name)
                    Toggle("Use this source", isOn: $enabled)
                    Toggle("Anchor source", isOn: $anchor)
                        .onChange(of: anchor) { _, value in if value { rotate = false } }
                    if cfg?.managed == true {
                        Toggle("Automatic rotation", isOn: $rotate).disabled(anchor)
                    }
                } footer: {
                    Text("Anchors cannot rotate. Rotation can activate a standby profile even when it is not currently in use; turn rotation off to exclude it. Radios with anchors or multiple active stations are not switched automatically.")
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
                ToolbarItem(placement: .confirmationAction) { Button(saving ? "Saving…" : "Save") { save(first: false) }.disabled(saving) }
            }
            .onAppear {
                name = cfg?.name ?? link.title
                enabled = cfg?.enabled != false
                anchor = cfg?.anchor == true
                rotate = cfg?.rotate == true && !anchor
                if let w = cfg?.weight, let n = Double(w) { auto = false; weight = n } else { auto = true }
            }
            .confirmationDialog("Remove \(link.title)?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    Task {
                        guard !saving else { return }
                        saving = true
                        defer { saving = false }
                        formError = nil
                        if await model.run("jc", "uplink_remove", ["iface": link.iface], done: "Removed \(link.title).") != nil {
                            await done()
                            dismiss()
                        } else {
                            formError = model.toast ?? "Removal failed. Refresh before retrying."
                        }
                    }
                }
            }
        }
    }

    private func save(first: Bool) {
        guard !saving else { return }
        guard let sec = cfg?.sec else {
            formError = "Source configuration is unavailable. Close this editor and refresh the source list."
            return
        }
        saving = true
        formError = nil
        var args: [String: Any] = ["sec": sec, "name": name, "enabled": enabled, "anchor": anchor, "rotate": rotate && !anchor, "weight": auto ? "auto" : String(Int(weight))]
        if first { args["first"] = true }
        Task {
            defer { saving = false }
            if await model.run("jc", "uplink_set", args, done: "Saved.") != nil {
                await done()
                dismiss()
            } else {
                formError = model.toast ?? "Saving failed. Refresh before retrying."
            }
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
    @State private var confirmSwitch = false
    @State private var formError: String?
    @State private var kind = "saved"
    @State private var selectedAP: RScan.Net?
    @State private var scanSource: String?

    private var free: [RUplinks.Radio] { radios.filter { $0.busy == nil } }
    private var selectedRadio: RUplinks.Radio? { radios.first { $0.sec == radio } }
    private var occupiedBy: String? { selectedRadio?.busy }
    private var actionTitle: String {
        kind == "auto" ? "Add to rotation" : kind == "saved" ? "Save profile" : occupiedBy == nil ? "Connect" : "Switch"
    }
    private var canConnect: Bool {
        selectedRadio != nil && !ssid.isEmpty && ssid.utf8.count <= 32 &&
        (key.isEmpty || (8...63).contains(key.utf8.count)) && !scanning && !saving
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Radio", selection: $radio) {
                        ForEach(radios) { r in
                            Text(r.bandLabel + (r.busy == nil ? "" : " (in use)")).tag(r.sec)
                        }
                    }
                    Picker("Connection mode", selection: $kind) {
                        if occupiedBy != nil {
                            Text("Replace existing").tag("replace")
                        } else {
                            Text("Connect now").tag("replace")
                        }
                        Text("Automatic rotation").tag("auto")
                        Text("Save for later").tag("saved")
                    }
                    if let occupiedBy, kind == "replace" {
                        Text("\(occupiedBy) already uses this radio. Save another profile or replace the existing upstream.")
                            .font(.footnote)
                    }
                    ForEach(radios.filter { $0.busy != nil }) { r in
                        LabeledContent(r.bandLabel, value: "taken by \(r.busy ?? "an upstream")")
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Connecting or replacing an upstream may briefly interrupt that radio. Save for later stays inactive.")
                }
                Section {
                    Button {
                        Task { await runScan() }
                    } label: {
                        HStack { Text(scanning ? "Scanning…" : "Scan for networks"); if scanning { Spacer(); ProgressView() } }
                    }
                    .disabled(scanning || radio.isEmpty)
                    if scanSource == "cache" {
                        Text("Recently seen networks (driver cache). Live scanning was unavailable.")
                            .font(.caption).foregroundStyle(.orange)
                    }
                    ForEach(scan.filter { ($0.s ?? "").isEmpty == false }) { n in
                        Button {
                            if name.isEmpty || name == ssid { name = n.s ?? "" }
                            if ssid != (n.s ?? "") { key = "" }
                            ssid = n.s ?? ""
                            selectedAP = n
                            formError = nil
                        } label: {
                            HStack {
                                Text(n.s ?? "").foregroundStyle(.primary)
                                if selectedAP?.id == n.id { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                                Spacer()
                                Text(n.c.map { "Ch \($0)" } ?? "").font(.caption2).foregroundStyle(.secondary)
                                Text(n.g.map { "\($0) dBm" } ?? "").font(.caption).foregroundStyle(.secondary)
                                SignalBars(bars: RFmt.bars(n.g))
                            }
                        }
                    }
                } header: { Text("Network") }
                Section {
                    TextField("Network name", text: $ssid).autocorrectionDisabled().textInputAutocapitalization(.never)
                    SecureField("Password (blank if open)", text: $key)
                    TextField("What to call it", text: $name)
                    if let selectedRadio { LabeledContent("Selected radio", value: selectedRadio.bandLabel) }
                    if let formError { Text(formError).foregroundStyle(.red).font(.footnote) }
                    Button(actionTitle) { requestConnect() }
                        .disabled(!canConnect)
                }
            }
            .navigationTitle("Add a source")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else {
                        Button(actionTitle) { requestConnect() }
                            .disabled(!canConnect)
                    }
                }
            }
            .onAppear { if radio.isEmpty { radio = free.first?.sec ?? radios.first?.sec ?? "" } }
            .onChange(of: radio) { _, _ in scan = []; ssid = ""; key = ""; name = ""; selectedAP = nil; scanSource = nil; kind = "saved"; formError = nil }
            .confirmationDialog("Switch upstream on this radio?", isPresented: $confirmSwitch, titleVisibility: .visible) {
                Button("Switch to \(ssid)", role: .destructive) { Task { await add() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This disconnects \(occupiedBy ?? "the current source") on \(selectedRadio?.bandLabel ?? radio). Wi-Fi may briefly restart. Use a free radio instead to keep the existing source.")
            }
        }
    }

    private func runScan() async {
        scanning = true
        let requestedRadio = radio
        scan = []
        selectedAP = nil
        scanSource = nil
        formError = nil
        defer { scanning = false }
        do {
            let o = try await model.link.call("scan", ["radio": requestedRadio], timeout: 20)
            let result = try decodeJSON(RScan.self, o)
            if radio == requestedRadio { scan = result.nets ?? []; scanSource = result.source }
        } catch {
            if radio == requestedRadio { formError = error.localizedDescription }
        }
    }

    private func requestConnect() {
        guard canConnect else { return }
        if occupiedBy != nil && kind == "replace" { confirmSwitch = true }
        else { Task { await add() } }
    }

    private func add() async {
        guard canConnect else { return }
        saving = true
        formError = nil
        defer { saving = false }
        var args: [String: Any] = ["radio": radio, "ssid": ssid, "key": key, "name": name.isEmpty ? ssid : name]
        if kind == "saved" || kind == "auto" { args["kind"] = kind }
        else if let occupiedBy {
            if kind == "replace" { args["replace"] = occupiedBy }
        }
        do {
            let r = try await model.link.call("uplink_add", args, timeout: 20)
            guard r["ok"] as? Bool == true else {
                formError = "Router did not confirm the request."
                return
            }
            model.say(kind == "auto" ? "Added \(ssid) to rotation." : kind == "saved" ? "Saved \(ssid)." : "Connection requested for \(ssid). Check Internet sources for link status.")
            await done()
            dismiss()
        } catch {
            formError = error.localizedDescription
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
