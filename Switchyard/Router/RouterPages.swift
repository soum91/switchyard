import SwiftUI

// MARK: - Devices

struct ClientsView: View {
    @ObservedObject var model: RouterModel
    @ObservedObject private var names = DeviceNames.shared
    @State private var search = ""
    @State private var renaming: String?

    private func title(_ c: RClient) -> String { names.title(host: c.n, mac: c.m, ip: c.i, mdns: c.discoveryName, model: c.discoveryModel, services: c.discoveryServices, inferredVendor: c.fvendor, inferredClass: c.fclass) }

    private func filtered(_ all: [RClient]) -> [RClient] {
        let f = search.isEmpty ? all : all.filter {
            title($0).localizedCaseInsensitiveContains(search) || ($0.n ?? "").localizedCaseInsensitiveContains(search)
                || ($0.i ?? "").contains(search) || $0.m.contains(search.lowercased())
        }
        return f.sorted { title($0).localizedCaseInsensitiveCompare(title($1)) == .orderedAscending }
    }

    private var confirmed: [RClient] {
        (model.clients?.c ?? []).filter { $0.evidence == "associated" }
    }

    private var observed: [RClient] {
        (model.clients?.observed ?? []) + (model.clients?.c ?? []).filter { $0.evidence != "associated" }
    }

    var body: some View {
        List {
            if model.clientError != nil {
                Section { Text("Refresh failed: " + (model.clientError ?? "")).foregroundStyle(.orange) }
            }
            if let stamp = model.clientsUpdated {
                Section {
                    LabeledContent("Last successful refresh", value: stamp.formatted(date: .omitted, time: .standard))
                    if model.clientError != nil { Text("Showing previous snapshot, not live status.").font(.caption) }
                    if (model.clients?.v ?? 0) < 9 {
                        Text("Update router plugin to v9 for verified client counts.").font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            Section {
                Button {
                    Task { await model.loadClients(discover: true) }
                } label: {
                    HStack {
                        Label("Refresh device identification", systemImage: "magnifyingglass")
                        if model.identifyingClients { Spacer(); ProgressView() }
                    }
                }
                .disabled(model.identifyingClients)
            } footer: {
                Text("On-demand network discovery. Ordinary refreshes use local association data and cached names.")
            }
            Section {
                ForEach(filtered(confirmed)) { c in row(c, online: true) }
                if confirmed.isEmpty { Text("No confirmed local Wi-Fi associations").foregroundStyle(.secondary) }
            } header: {
                Text("\(confirmed.count) directly associated")
            } footer: {
                Text("Only current hostapd associations on this router's APs. An extender is counted as one station; downstream devices are not included unless they associate directly.")
            }
            if !observed.isEmpty {
                Section {
                    ForEach(filtered(observed)) { c in row(c, online: false, observed: true) }
                } header: {
                    Text("\(observed.count) other / unverified")
                } footer: {
                    Text("Driver records, shared-network neighbors, upstream devices and cached entries are not counted as connected clients.")
                }
            }
            if let off = model.clients?.off, !off.isEmpty {
                Section("Blocked, not seen") {
                    ForEach(filtered(off)) { c in row(c, online: false) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Devices")
        .searchable(text: $search)
        .refreshable { await model.loadClients() }
        .task {
            while !Task.isCancelled {
                await model.loadClients()
                do { try await Task.sleep(for: .seconds(15)) } catch { break }
            }
        }
        .overlay(alignment: .bottom) { RouterToast(text: model.toast) }
        .deviceRename($renaming)
    }

    private func row(_ c: RClient, online: Bool, observed: Bool = false) -> some View {
        HStack(spacing: 12) {
            Image(systemName: c.connectionIcon)
                .frame(width: 24)
                .foregroundStyle(c.blocked ? Theme.bad : Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title(c)).lineLimit(1)
                    if c.g == true { Text("GUEST").font(.caption2.weight(.bold)).foregroundStyle(.secondary) }
                    if c.blocked { Text("BLOCKED").font(.caption2.weight(.bold)).foregroundStyle(Theme.bad) }
                    if c.priority { Text("PRIORITY").font(.caption2.weight(.bold)).foregroundStyle(Theme.accent) }
                }
                Text([c.i, c.bandLabel, RFmt.linkRate(c.r)].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
                if online || observed {
                    Text([c.evidenceLabel, c.w, c.ap ?? c.port, c.neighbor].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if let note = names.note(host: c.n, mac: c.m, mdns: c.discoveryName, model: c.discoveryModel, services: c.discoveryServices, inferredVendor: c.fvendor, inferredClass: c.fclass, ssdp: c.ssdp) {
                    Text(note).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
                Text(c.m.uppercased()).font(.caption2.monospaced()).foregroundStyle(.tertiary)
            }
            Spacer()
            if model.busy.contains("c-" + c.m) { ProgressView() }
            else if c.wireless { SignalBars(bars: RFmt.bars(c.s)) }
        }
        .swipeActions(edge: .leading) {
            if model.clientError == nil && !c.blocked {
                Button(c.priority ? "Normal" : "Priority") { Task { await model.priority(c, !c.priority) } }
                    .tint(c.priority ? .gray : Theme.accent)
            }
        }
        .swipeActions(edge: .trailing) {
            if c.blocked || (online && model.clientError == nil) {
                Button(c.blocked ? "Unblock" : "Block") { Task { await model.block(c, !c.blocked) } }
                    .tint(c.blocked ? Theme.good : Theme.bad)
            }
            if model.clientError == nil && (online || (observed && c.evidence == "driver")) {
                Button("Kick") { Task { await model.kick(c) } }.tint(.orange)
            }
        }
        .contextMenu {
            Button { renaming = c.m } label: { Label("Rename", systemImage: "pencil") }
            Button { Task { await model.priority(c, !c.priority) } } label: {
                Label(c.priority ? "Normal priority" : "High priority", systemImage: c.priority ? "arrow.down.circle" : "bolt.circle")
            }
            Button { UIPasteboard.general.string = c.m } label: { Label("Copy MAC address", systemImage: "doc.on.doc") }
            if let ip = c.i { Button { UIPasteboard.general.string = ip } label: { Label("Copy IP address", systemImage: "doc.on.doc") } }
        }
    }
}

// MARK: - Blocked sites

struct BlockingView: View {
    @ObservedObject var model: RouterModel
    @State private var entry = ""

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("example.com", text: $entry)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .submitLabel(.done)
                    if model.busy.contains("dom") { ProgressView() }
                }
                HStack {
                    Button("Block") { submit("block") }
                    Spacer()
                    if model.domains?.pkg != nil {
                        Button("Always allow") { submit("allow") }
                    }
                }
                .buttonStyle(.borderless)
                .disabled(entry.trimmingCharacters(in: .whitespaces).isEmpty)
            } footer: {
                Text(model.domains?.pkg != nil
                     ? "Blocks and allows go into adblock-fast, which reloads its lists in the background (about a minute)."
                     : "Blocks go into a dnsmasq file on the router and work right away.")
            }

            if let d = model.domains {
                if let b = d.block, !b.isEmpty {
                    Section("Blocked by you") {
                        ForEach(b, id: \.self) { x in domainRow(x, icon: "nosign", color: Theme.bad) }
                    }
                }
                if let a = d.allow, !a.isEmpty {
                    Section("Always allowed") {
                        ForEach(a, id: \.self) { x in domainRow(x, icon: "checkmark.shield", color: Theme.good) }
                    }
                }
                if let m = d.manual, !m.isEmpty {
                    Section("Hand-made blocks (dnsmasq)") {
                        ForEach(m) { x in
                            domainRow(x.d, icon: "nosign", color: x.on == false ? .secondary : Theme.bad, note: x.f)
                        }
                    }
                }
                if let l = d.lists, !l.isEmpty {
                    Section("Block lists") {
                        ForEach(l) { x in
                            HStack {
                                Text(x.f)
                                Spacer()
                                Text("\((x.n ?? 0).formatted()) domains\(x.on == false ? " · paused" : "")").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } else {
                ProgressView()
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Blocked sites")
        .refreshable { await model.loadDomains() }
        .task { await model.loadDomains() }
        .overlay(alignment: .bottom) { RouterToast(text: model.toast) }
    }

    private func submit(_ action: String) {
        let d = entry.trimmingCharacters(in: .whitespaces)
        guard !d.isEmpty else { return }
        entry = ""
        Task { await model.domain(d, action) }
    }

    private func domainRow(_ d: String, icon: String, color: Color, note: String? = nil) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(color)
            VStack(alignment: .leading) {
                Text(d)
                if let note { Text(note).font(.caption2).foregroundStyle(.secondary) }
            }
        }
        .swipeActions {
            Button("Remove", role: .destructive) { Task { await model.domain(d, "remove") } }
        }
    }
}

// MARK: - Wi-Fi

struct WifiView: View {
    @ObservedObject var model: RouterModel
    @State private var editing: RWifi.Iface?
    @State private var guestSheet = false
    @State private var scanning: String?
    @State private var scan: RScan?
    @State private var powerRadio: RWifi.Radio?
    @State private var powerEntry = ""
    @State private var powerPrompt = false

    var body: some View {
        List {
            if let w = model.wifi {
                if let off = w.offload {
                    Section {
                        Toggle(isOn: Binding(get: { off }, set: { on in
                            Task {
                                await model.run("offload", "offload", ["on": on],
                                                done: on ? "Flow offloading on. The firewall restarts for a second." : "Flow offloading off. Devices will be much slower.")
                                await model.loadWifi()
                            }
                        })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Flow offloading")
                                Text(off ? "Connections skip the full firewall once they're set up, so the router keeps up with your internet."
                                         : "Off: the router checks every packet and caps your devices at about 15-20 Mbps. Turn it on.")
                                    .font(.caption).foregroundStyle(off ? Color.secondary : Color.orange)
                            }
                        }
                        .disabled(model.busy.contains("offload"))
                    }
                }
                ForEach(w.radios ?? []) { r in
                    Section {
                        radioRow(r)
                        ForEach((w.ifaces ?? []).filter { $0.radio == r.sec }) { i in
                            Button { editing = i } label: { ifaceRow(i) }
                                .foregroundStyle(.primary)
                        }
                    } header: {
                        Text(r.bandLabel)
                    } footer: {
                        if r.locked == true {
                            Text("This radio also connects to the upstream Wi-Fi, so it stays on that network's channel.")
                        }
                    }
                }
                Section {
                    Toggle(isOn: Binding(get: { w.guest == true }, set: { on in
                        if on { guestSheet = true } else { Task { await guestOff() } }
                    })) {
                        Label("Guest network", systemImage: "person.2.wave.2")
                    }
                    .disabled(model.busy.contains("guest"))
                } footer: {
                    Text("A separate network on both bands that reaches the internet but not your devices or the router's settings.")
                }
            } else {
                ProgressView()
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Wi-Fi")
        .alert("Custom transmit power", isPresented: $powerPrompt) {
            TextField("dBm (0–99)", text: $powerEntry).keyboardType(.numberPad)
            Button("Apply") {
                guard let r = powerRadio else { return }
                let entry = powerEntry.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let value = Int(entry), (0...99).contains(value) else {
                    model.say("Enter a whole dBm value from 0 to 99.")
                    powerRadio = nil
                    return
                }
                setPower(r, String(value))
                powerRadio = nil
            }
            Button("Cancel", role: .cancel) { powerRadio = nil }
        } message: {
            Text("Requests a dBm value directly, including values outside the advertised list. The driver may clamp or reject it. Check live power after Wi-Fi restarts.")
        }
        .refreshable { await model.loadWifi() }
        .task { await model.loadWifi() }
        .overlay(alignment: .bottom) { RouterToast(text: model.toast) }
        .sheet(item: $editing) { i in
            IfaceEditor(model: model, iface: i)
        }
        .sheet(isPresented: $guestSheet) {
            GuestSheet(model: model)
        }
        .sheet(item: Binding(get: { scan.map { ScanBox(scan: $0) } }, set: { if $0 == nil { scan = nil } })) { box in
            ScanSheet(scan: box.scan)
        }
    }

    private func guestOff() async {
        await model.run("guest", "guest", ["on": false], done: "Guest network off.")
        await model.loadWifi()
    }

    private func powerLabel(_ r: RWifi.Radio) -> String {
        let now = r.power.map { "\($0) dBm live" } ?? "live unknown"
        if let set = r.txpower, !set.isEmpty, set != "auto" { return "\(set) requested · \(now)" }
        return "Auto · \(now)"
    }

    private func setPower(_ r: RWifi.Radio, _ value: String) {
        Task {
            await model.run("power-" + r.sec, "wifi_set", ["sec": r.sec, "txpower": value],
                            done: value == "auto" ? "Driver maximum requested. Wi-Fi restarts briefly; refresh to check live power." : "Requested \(value) dBm. Wi-Fi restarts briefly; refresh to check live power.")
            await model.loadWifi()
        }
    }

    private func setOpt(_ r: RWifi.Radio, _ key: String, _ on: Bool, _ what: String) {
        Task {
            await model.run("opt-" + r.sec, "wifi_set", ["sec": r.sec, "opts": [key: on]], done: "\(what) \(on ? "on" : "off"). Wi-Fi on \(r.bandLabel) restarts for a few seconds; if it doesn't come back, the old settings return by themselves within a minute.")
            await model.loadWifi()
        }
    }

    @ViewBuilder private func radioOptions(_ r: RWifi.Radio) -> some View {
        let o = r.opts
        if o?.fair == true {
            optToggle(r, "fair", true, "Fair airtime", "On this router it slows forwarded traffic badly. Turn it off.")
        }
        optToggle(r, "mu", o?.mu, "MU-MIMO", "Sends to several devices at once on separate antenna streams.")
        optToggle(r, "su", o?.su, "Beamforming", "Aims the signal at each device instead of spraying it evenly.")
        optToggle(r, "twt", o?.twt, "Target Wake Time", "Wi-Fi 6 devices sleep between scheduled wake-ups, which saves their battery.")
        optToggle(r, "color", o?.color, "BSS coloring", "Lets the radio talk over neighbours' networks on the same channel instead of waiting for them.")
        optToggle(r, "m2u", o?.m2u, "Multicast to unicast", "Sends group traffic (casting, discovery) to each device at its own speed instead of the slowest rate.")
        Text("OFDMA is always on with Wi-Fi 6.").font(.caption).foregroundStyle(.secondary)
    }

    private func optToggle(_ r: RWifi.Radio, _ key: String, _ value: Bool?, _ title: String, _ detail: String) -> some View {
        Toggle(isOn: Binding(get: { value ?? false }, set: { setOpt(r, key, $0, title) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .disabled(value == nil || model.busy.contains("opt-" + r.sec))
    }

    private func radioRow(_ r: RWifi.Radio) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Channel")
                Spacer()
                if r.locked == true {
                    Text(r.live.map(String.init) ?? r.channel ?? "auto").foregroundStyle(.secondary)
                } else {
                    Menu {
                        ForEach(r.channels, id: \.self) { ch in
                            Button(ch == "auto" ? "Auto" : ch) {
                                Task {
                                    await model.run("ch-" + r.sec, "wifi_set", ["sec": r.sec, "channel": ch], done: "Channel set. Wi-Fi restarts for a few seconds.")
                                    await model.loadWifi()
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text((r.channel ?? "auto") == "auto" ? "Auto" + (r.live.map { " (\($0))" } ?? "") : (r.channel ?? ""))
                            Image(systemName: "chevron.up.chevron.down").font(.caption)
                        }
                    }
                }
                if model.busy.contains("ch-" + r.sec) { ProgressView() }
            }
            HStack {
                Text("Transmit power")
                Spacer()
                Menu {
                    Button("Auto (driver maximum)") { setPower(r, "auto") }
                    Button("Custom dBm…") {
                        powerEntry = r.txpower ?? r.power.map(String.init) ?? ""
                        powerRadio = r
                        powerPrompt = true
                    }
                    ForEach((r.powers ?? []).sorted(by: >), id: \.self) { p in
                        Button("\(p) dBm" + (p == r.powers?.max() ? " (driver list max)" : "")) { setPower(r, String(p)) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(powerLabel(r))
                        Image(systemName: "chevron.up.chevron.down").font(.caption)
                    }
                }
                if model.busy.contains("power-" + r.sec) { ProgressView() }
            }
            .font(.subheadline)
            if let filtered = r.rssi_filtered {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("RSSI rejection filters")
                        Text(filtered ? "Weak devices can be refused or ignored" : "Off: no RSSI association/probe cutoff")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if filtered {
                        Button("Remove") {
                            Task {
                                await model.run("rssi-" + r.sec, "wifi_set", ["sec": r.sec, "clear_rssi": true],
                                                done: "RSSI rejection filters disabled. Wi-Fi restarts briefly.")
                                await model.loadWifi()
                            }
                        }.disabled(model.busy.contains("rssi-" + r.sec))
                    }
                }.font(.subheadline)
            }
            if let chains = r.chains {
                LabeledContent("Antennas", value: "\(chains)×\(chains) MIMO" + ((r.chainsOn ?? chains) < chains ? ", only \(r.chainsOn ?? 0) switched on" : ""))
                    .font(.subheadline)
            }
            DisclosureGroup("Wi-Fi 6 options") { radioOptions(r) }
                .font(.subheadline)
            HStack {
                Button {
                    Task {
                        await model.run("restart-" + r.sec, "wifi_restart", ["radio": r.sec],
                                        done: "Restarting \(r.bandLabel). Devices on it drop for about 15 seconds.")
                        try? await Task.sleep(for: .seconds(15))
                        await model.loadWifi()
                    }
                } label: {
                    Label("Restart \(r.bandLabel)", systemImage: "arrow.clockwise")
                }
                .disabled(model.busy.contains("restart-" + r.sec))
                if model.busy.contains("restart-" + r.sec) { Spacer(); ProgressView() }
            }
            .font(.subheadline)
            HStack {
                Button {
                    Task {
                        scanning = r.sec
                        defer { scanning = nil }
                        if let o = await model.run("scan-" + r.sec, "scan", ["radio": r.sec], timeout: 20),
                           let s = try? decodeJSON(RScan.self, o) { scan = s }
                    }
                } label: {
                    Label(scanning == r.sec ? "Scanning…" : "Scan nearby networks", systemImage: "dot.radiowaves.left.and.right")
                }
                .disabled(scanning != nil)
                Spacer()
                Toggle("Radio on", isOn: Binding(get: { r.disabled != true }, set: { on in
                    Task {
                        await model.run("ch-" + r.sec, "wifi_set", ["sec": r.sec, "disabled": !on], done: on ? "Radio on." : "Radio off.")
                        await model.loadWifi()
                    }
                }))
                .labelsHidden()
                .disabled(r.locked == true)
            }
            .font(.subheadline)
            .buttonStyle(.borderless)
        }
    }

    private func ifaceRow(_ i: RWifi.Iface) -> some View {
        HStack(spacing: 12) {
            Image(systemName: i.isUplink ? "arrow.down.to.line" : i.guest == true ? "person.2" : "wifi")
                .frame(width: 24)
                .foregroundStyle(i.disabled == true ? .secondary : Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(i.ssid ?? i.sec)
                Text(i.isUplink ? "Upstream connection" : (i.guest == true ? "Guest" : "Your network") + (i.hidden == true ? " · hidden" : "") + (i.disabled == true ? " · off" : ""))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }
    }
}

struct ScanBox: Identifiable { let scan: RScan; var id: String { scan.radio ?? "scan" } }

struct ScanSheet: View {
    let scan: RScan
    @Environment(\.dismiss) private var dismiss

    private var byChannel: [(Int, Int)] {
        var d: [Int: Int] = [:]
        for n in scan.nets ?? [] { if let c = n.c { d[c, default: 0] += 1 } }
        return d.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Networks per channel") {
                    ForEach(byChannel, id: \.0) { item in
                        HStack {
                            Text("Channel \(item.0)")
                            Spacer()
                            Text("\(item.1)").foregroundStyle(item.1 > 3 ? Theme.bad : .secondary)
                        }
                    }
                }
                Section("Nearby") {
                    ForEach(scan.nets ?? []) { n in
                        HStack {
                            VStack(alignment: .leading) {
                                Text((n.s ?? "").isEmpty ? "(hidden)" : n.s ?? "")
                                Text("Channel \(n.c.map(String.init) ?? "?")").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(n.g.map { "\($0) dBm" } ?? "").font(.caption).foregroundStyle(.secondary)
                            SignalBars(bars: RFmt.bars(n.g))
                        }
                    }
                }
            }
            .navigationTitle("Scan")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct IfaceEditor: View {
    @ObservedObject var model: RouterModel
    let iface: RWifi.Iface
    @Environment(\.dismiss) private var dismiss
    @State private var ssid = ""
    @State private var key = ""
    @State private var hidden = false
    @State private var enabled = true
    @State private var showKey = false
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                if iface.isUplink {
                    Section {
                        Text("This is how the router gets its internet. Change it only if the upstream network's name or password changed, or the router will go offline.")
                            .font(.footnote).foregroundStyle(Theme.bad)
                    }
                }
                Section("Network") {
                    TextField("Name", text: $ssid).autocorrectionDisabled().textInputAutocapitalization(.never)
                    HStack {
                        if showKey {
                            TextField("Password", text: $key).autocorrectionDisabled().textInputAutocapitalization(.never)
                        } else {
                            SecureField("Password", text: $key)
                        }
                        Button { showKey.toggle() } label: { Image(systemName: showKey ? "eye.slash" : "eye") }.buttonStyle(.borderless)
                    }
                    if !iface.isUplink {
                        Toggle("Hidden", isOn: $hidden)
                    }
                    Toggle("On", isOn: $enabled)
                }
                Section {
                    LabeledContent("Security", value: iface.enc ?? "–")
                    if let i = iface.ifname { LabeledContent("Interface", value: i) }
                }
            }
            .navigationTitle(iface.ssid ?? iface.sec)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else { Button("Save") { save() }.disabled(ssid.isEmpty) }
                }
            }
            .onAppear {
                ssid = iface.ssid ?? ""
                key = iface.key ?? ""
                hidden = iface.hidden == true
                enabled = iface.disabled != true
            }
        }
    }

    private func save() {
        var args: [String: Any] = ["sec": iface.sec]
        if ssid != (iface.ssid ?? "") { args["ssid"] = ssid }
        if key != (iface.key ?? "") { args["key"] = key }
        if hidden != (iface.hidden == true) { args["hidden"] = hidden }
        if enabled != (iface.disabled != true) { args["disabled"] = !enabled }
        guard args.count > 1 else { dismiss(); return }
        saving = true
        Task {
            let r = await model.run("wifi", "wifi_set", args, done: "Saved. Wi-Fi restarts for a few seconds, phones on it will reconnect.")
            saving = false
            if r != nil {
                await model.loadWifi()
                dismiss()
            }
        }
    }
}

struct GuestSheet: View {
    @ObservedObject var model: RouterModel
    @Environment(\.dismiss) private var dismiss
    @State private var ssid = "Guest"
    @State private var key = ""
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $ssid).autocorrectionDisabled()
                    TextField("Password (8+ characters)", text: $key).autocorrectionDisabled().textInputAutocapitalization(.never)
                } footer: {
                    Text("Guests get their own 192.168.9.x network. They can't see your devices, and devices on it can't see each other.")
                }
                Section {
                    Button("Make a random password") {
                        let a = Array("abcdefghjkmnpqrstuvwxyz23456789")
                        key = String((0..<12).map { _ in a.randomElement()! })
                    }
                }
            }
            .navigationTitle("Guest network")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else {
                        Button("Turn on") {
                            saving = true
                            Task {
                                let r = await model.run("guest", "guest", ["on": true, "ssid": ssid, "key": key], done: "Guest network coming up. Give it 20 seconds.", timeout: 15)
                                saving = false
                                await model.loadWifi()
                                if r != nil { dismiss() }
                            }
                        }
                        .disabled(ssid.isEmpty || key.count < 8)
                    }
                }
            }
        }
    }
}

// MARK: - Light schedule

struct LedScheduleView: View {
    @ObservedObject var model: RouterModel
    @State private var enabled = false
    @State private var off = 23 * 60
    @State private var on = 7 * 60
    @State private var loaded = false

    var body: some View {
        Form {
            Section {
                Toggle("Turn the lights off at night", isOn: $enabled)
                if enabled {
                    DatePicker("Off at", selection: binding($off), displayedComponents: .hourAndMinute)
                    DatePicker("On at", selection: binding($on), displayedComponents: .hourAndMinute)
                }
            } footer: {
                Text("Runs on the router itself (cron), in its own time zone\(model.status?.zone.map { ", \($0)" } ?? ""). Replaces the old light lines in the crontab.")
            }
            Section {
                Button {
                    Task { await model.setLedSchedule(enabled: enabled, off: off.clock, on: on.clock) }
                } label: {
                    HStack {
                        Text("Save schedule")
                        if model.busy.contains("sched") { Spacer(); ProgressView() }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Light schedule")
        .overlay(alignment: .bottom) { RouterToast(text: model.toast) }
        .onAppear {
            guard !loaded, let l = model.status?.led else { return }
            loaded = true
            enabled = l.sch == true
            if let o = l.offAt.flatMap(Self.minutes) { off = o }
            if let o = l.onAt.flatMap(Self.minutes) { on = o }
        }
    }

    private func binding(_ m: Binding<Int>) -> Binding<Date> {
        Binding(get: { m.wrappedValue.clock }, set: {
            let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
            m.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        })
    }

    static func minutes(_ s: String) -> Int? {
        let p = s.split(separator: ":").compactMap { Int($0) }
        return p.count == 2 ? p[0] * 60 + p[1] : nil
    }
}

private extension Int {
    var clock: Date { Calendar.current.date(bySettingHour: self / 60, minute: self % 60, second: 0, of: .now) ?? .now }
}

// MARK: - Diagnostics

struct DiagnosticsView: View {
    @ObservedObject var model: RouterModel
    @State private var diag: RDiag?
    @State private var running = false
    @State private var kind = "netwatch"
    @State private var logs: [String] = []
    @State private var loadingLogs = false

    var body: some View {
        List {
            Section {
                Button {
                    Task {
                        running = true
                        if let o = await model.run("diag", "diag", timeout: 20) { diag = try? decodeJSON(RDiag.self, o) }
                        running = false
                    }
                } label: {
                    HStack { Text("Run connection test"); if running { Spacer(); ProgressView() } }
                }
                if let d = diag {
                    if let g = d.gw { pingRow("Upstream router", g) }
                    if let n = d.net { pingRow("Internet (1.1.1.1)", n) }
                    HStack {
                        Text("DNS")
                        Spacer()
                        Image(systemName: d.dns?.ok == true ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(d.dns?.ok == true ? Theme.good : Theme.bad)
                    }
                    if let w = d.warp {
                        LabeledContent("WARP handshake", value: RFmt.ago(w.hs))
                    }
                    ForEach(d.routes ?? [], id: \.self) { r in
                        Text(r).font(.caption2.monospaced()).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Connection")
            } footer: {
                if let d = diag { Text(verdict(d)) }
            }

            Section {
                Picker("Log", selection: $kind) {
                    Text("Drops").tag("netwatch")
                    Text("System").tag("system")
                    Text("Kernel").tag("kernel")
                    Text("Sources").tag("junction")
                }
                .pickerStyle(.segmented)
                if loadingLogs { ProgressView() }
                if logs.isEmpty && !loadingLogs {
                    Text(kind == "netwatch" ? "No drops logged." : "Nothing here.").foregroundStyle(.secondary)
                }
                ForEach(Array(logs.reversed().enumerated()), id: \.offset) { _, l in
                    Text(l).font(.caption2.monospaced()).textSelection(.enabled)
                }
                if kind == "netwatch" && !logs.isEmpty {
                    Button("Clear drop log", role: .destructive) {
                        Task { _ = await model.run("logs", "logs", ["kind": "clear"], done: "Cleared."); await loadLogs() }
                    }
                }
            } header: {
                Text("Logs (newest first)")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Diagnostics")
        .overlay(alignment: .bottom) { RouterToast(text: model.toast) }
        .task(id: kind) { await loadLogs() }
        .refreshable { await loadLogs() }
    }

    private func loadLogs() async {
        loadingLogs = true
        defer { loadingLogs = false }
        do {
            let r = try decodeJSON(RLogs.self, try await model.link.call("logs", ["kind": kind, "lines": 150], timeout: 12))
            logs = r.lines ?? []
        } catch {
            model.say(error.localizedDescription)
        }
    }

    private func pingRow(_ title: String, _ p: RDiag.Ping) -> some View {
        HStack {
            Text(title)
            Spacer()
            if p.ok == true, let ms = p.ms { Text(String(format: "%.0f ms", ms)).foregroundStyle(.secondary) }
            Image(systemName: p.ok == true ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(p.ok == true ? Theme.good : Theme.bad)
        }
    }

    private func verdict(_ d: RDiag) -> String {
        if d.gw?.ok == false { return "The router can't reach the upstream router. The Wi-Fi link to it is down or it's rebooting." }
        if d.net?.ok == false { return "The upstream router answers but the internet doesn't. If WARP is on, try turning it off." }
        if d.dns?.ok == false { return "The internet works but names don't resolve. Check ad blocking and dnsmasq." }
        return "Everything answers."
    }
}

// MARK: - System

struct SystemView: View {
    @ObservedObject var model: RouterModel
    @State private var confirmReboot = false

    var body: some View {
        List {
            if let s = model.sys {
                Section("Router") {
                    LabeledContent("Model", value: s.model ?? "–")
                    LabeledContent("Firmware", value: s.release ?? "–")
                    LabeledContent("Target", value: s.target ?? "–")
                    LabeledContent("Kernel", value: s.kernel ?? "–")
                    LabeledContent("Packages", value: s.packages.map(String.init) ?? "–")
                    if let st = model.status?.storage {
                        LabeledContent("Free space", value: "\(RFmt.kb(st.free)) of \(RFmt.kb(st.total))")
                    }
                    if let m = model.status?.mem {
                        LabeledContent("Free memory", value: "\(RFmt.bytes(m.avail)) of \(RFmt.bytes(m.total))")
                    }
                }
                Section {
                    Button {
                        Task {
                            await model.run("up", "upgrades")
                            for _ in 0..<20 {
                                try? await Task.sleep(for: .seconds(3))
                                await model.loadSys()
                                if model.sys?.checking != true { break }
                            }
                        }
                    } label: {
                        HStack { Text("Check for package updates"); if s.checking == true { Spacer(); ProgressView() } }
                    }
                    .disabled(s.checking == true)
                    if let u = s.upgrades {
                        if u.isEmpty { Text("Everything is up to date.").foregroundStyle(.secondary) }
                        ForEach(u, id: \.self) { Text($0).font(.caption.monospaced()) }
                    }
                } header: {
                    Text("Updates")
                } footer: {
                    Text("This only lists them. Updating packages on a router this small is safer from SSH, one at a time.")
                }
            } else {
                ProgressView()
            }
            Section {
                Button("Reboot router", role: .destructive) { confirmReboot = true }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("System")
        .task { await model.loadSys() }
        .overlay(alignment: .bottom) { RouterToast(text: model.toast) }
        .confirmationDialog("Reboot the router?", isPresented: $confirmReboot, titleVisibility: .visible) {
            Button("Reboot", role: .destructive) { Task { await model.reboot() } }
        } message: {
            Text("Everything on it drops for about a minute. The drop log and the WARP route come back on their own.")
        }
    }
}
