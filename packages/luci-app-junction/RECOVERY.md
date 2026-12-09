# Wi-Fi recovery in Junction 1.1

Junction health checks never disable a radio/source or reload Wi-Fi. Explicit source
add/remove/toggle and opt-in rotation go through an independent recovery service.
The Switchyard router plugin must be updated to RPC v20 to use guarded toggles.
Parallel upstream activation is blocked; saved profiles remain available.

## Automatic behavior

`/etc/init.d/junction-recovery` starts before Junction at boot and has its own
procd respawn policy. Stopping/crashing Junction does not stop recovery.

- An expected-on AP must report `ENABLED` through hostapd, not merely exist in
  `iw dev`. A healthy configuration is saved after 15 seconds of stable AP state.
- Before a Junction wireless edit, a root-only snapshot of the affected radio and
  its interfaces is saved under `/etc/junction-recovery`. Writes use private UCI
  staging so a killed Junction writer cannot leave global unsaved wireless deltas.
- If the AP stays unavailable for 60 seconds after the edit, restore that radio's
  snapshot, stop Junction/rotation, and reload only that radio. A successful edit
  is accepted after the AP has been healthy for 15 seconds.
- For an enabled AP that fails without a pending edit, request `wifi up RADIO`
  after 60 seconds. A persistent failure after another 60 seconds triggers local
  AP rescue: pause station/client interfaces on that radio, preserve its saved
  local SSID/key, stop Junction/rotation, and reload that radio. Other radios and
  intentionally disabled guest APs are preserved. Wireless upstream internet on
  the rescued radio may be interrupted. This fallback runs once per outage.
- Intentional radio/AP disables are respected outside protected edits. An
  external saved edit supersedes a sealed Junction transaction; unsaved wireless
  edits block configuration recovery. Unknown ubus observations and legitimate
  DFS CAC pause outage timing. Polling is every five seconds plus RPC time.
- Persistent edit markers and snapshots survive a reboot; the outage timer is
  rebased to the new uptime. Wall-clock/NTP jumps cannot expire it early.
- No automatic reboot, factory reset, firmware flash, regulatory-domain change,
  or unrelated WireGuard disable is performed.

## Installation while package builds are unavailable

The installer only selects recovery-capable 1.1.3 APKs. Older releases are
excluded. Set `JUNCTION_SOURCE_ONLY=1` when running the installer to stage and
install the current source files directly, without querying or installing APKs.
Source installs display `1.1.3-source`; package installs display their APK version.
Update the Switchyard router plugin first so source toggles use RPC v20.

## Source removal

Junction serializes configuration writes and watchdog operations with a kernel
file lock. Removing a source or saving a standby profile works during recovery
observation and with an unavailable AP. Rollback snapshots incorporate the
individual edited station. External unsaved UCI changes must be resolved first.

The managed station's wireless configuration determines whether removing it
requires a netifd reload. A source can be excluded from routing while its
station remains connected. Removing that source disconnects the upstream and
can briefly interrupt Wi-Fi on its radio. Removing an imported source only
removes Junction membership. Deleting the last source keeps the list empty on
subsequent installs.

## Phone controls

LuCI > Network > Junction shows watchdog state and installed package version.
The **Restore local Wi-Fi** button confirms an AP-only rescue on the chosen
radio. Access through the other band remains possible when only one radio fails;
if all Wi-Fi is unavailable, the independent watchdog handles recovery.

Shell equivalents (one command at a time):

```sh
junction-recovery status
junction-recovery rescue radio0
junction-recovery restore radio0
logread -e junction-recovery
```

`restore` needs an existing healthy snapshot. `rescue` requires at least one
configured, enabled AP, preserves its credentials, and pauses that radio's station
interfaces. It refuses to overwrite pending external wireless edits. If restoring
an old source would require a network interface since removed by the user, local
AP rescue is the fallback; network/firewall files are not blindly restored.

## Stock OpenWrt dependencies

The watchdog uses its own bounded command runner; it does not require the optional
BusyBox `timeout` applet or a network download to install it. Status separates a
live heartbeat from each radio's last observation (`healthy`, `status-unavailable`,
`dfs-check`, `ap-missing`, `off`, or `snapshot-blocked`). A running heartbeat alone
is not evidence that a radio backup is ready.

## Validation and limits

The host simulation runs the actual shell state machine against simulated UCI,
ubus, iw, and Wi-Fi commands. It covers recovery timing, disabled radios, killed
writers, healthy confirmation, manual intent, unknown RPC data, DFS, preserved
credentials/list options, retry limits, and isolation of the other radio. The profile tests additionally use the OpenWrt 25.12.5 UCI CLI to verify committed files after edits and rollback.

Physical ASUS RT-AX57M and phone UI testing are still required. A successful build
or simulation is not evidence of physical radio recovery. A kernel/hardware hang
or power loss can prevent a software watchdog from restoring service.
