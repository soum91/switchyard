# Changelog

## [build-60] - 2026-12-17

## Verified changes since build-56

- Keep flow offloading on; speed test reports refusals and falls back to OVH ([`39be1047`](https://github.com/soum91/switchyard/commit/39be1047b165d044d37b720caec30ac598fd0025); `Switchyard/Router/RouterModels.swift`, `Switchyard/Router/RouterPages.swift`, `Switchyard/Router/RouterSpeed.swift`, and 3 more)
- Wi-Fi: stop offering Fair airtime; it throttled forwarded traffic on mt76 ([`4e66119f`](https://github.com/soum91/switchyard/commit/4e66119f2ec7bd38c881365f4be397ad2686cc18); `Switchyard/Router/RouterPages.swift`, `router/switchyard`)
- Radio test: stand-ins for the commands setWifi's undo guard uses ([`e5c7a921`](https://github.com/soum91/switchyard/commit/e5c7a92155739b09764feda8623fe9e9dd952b64); `scripts/test_radio_controls.py`)
- Wi-Fi: drop the roaming option that stopped 2.4 GHz; undo radio changes that fail ([`40563548`](https://github.com/soum91/switchyard/commit/4056354836677ee0ffa8cf42614ff733a31fbb37); `Switchyard/Router/RouterPages.swift`, `router/switchyard`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-56...build-60)

## [junction-build-32] - 2026-12-17

## Verified changes since junction-build-31

- Keep flow offloading on; speed test reports refusals and falls back to OVH ([`39be1047`](https://github.com/soum91/switchyard/commit/39be1047b165d044d37b720caec30ac598fd0025); `Switchyard/Router/RouterModels.swift`, `Switchyard/Router/RouterPages.swift`, `Switchyard/Router/RouterSpeed.swift`, and 3 more)
- Wi-Fi: stop offering Fair airtime; it throttled forwarded traffic on mt76 ([`4e66119f`](https://github.com/soum91/switchyard/commit/4e66119f2ec7bd38c881365f4be397ad2686cc18); `Switchyard/Router/RouterPages.swift`, `router/switchyard`)
- Radio test: stand-ins for the commands setWifi's undo guard uses ([`e5c7a921`](https://github.com/soum91/switchyard/commit/e5c7a92155739b09764feda8623fe9e9dd952b64); `scripts/test_radio_controls.py`)
- Wi-Fi: drop the roaming option that stopped 2.4 GHz; undo radio changes that fail ([`40563548`](https://github.com/soum91/switchyard/commit/4056354836677ee0ffa8cf42614ff733a31fbb37); `Switchyard/Router/RouterPages.swift`, `router/switchyard`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-31...junction-build-32)

## [build-56] - 2026-12-17

## Verified changes since build-55

- Add custom dBm requests and removable RSSI cutoffs; firmware power caps remain ([`51d40405`](https://github.com/soum91/switchyard/commit/51d40405b4279dec10d4ddce24e5bd68a21789e6); `.github/workflows/build.yml`, `.github/workflows/packages.yml`, `Switchyard/Router/RouterModels.swift`, and 8 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-55...build-56)

## [lightsout-build-31] - 2026-12-17

## Verified changes since lightsout-build-22

- Add custom dBm requests and removable RSSI cutoffs; firmware power caps remain ([`51d40405`](https://github.com/soum91/switchyard/commit/51d40405b4279dec10d4ddce24e5bd68a21789e6); `.github/workflows/build.yml`, `.github/workflows/packages.yml`, `Switchyard/Router/RouterModels.swift`, and 8 more)
- Transmit power picker, Wi-Fi 6 options, high-priority devices, honest ping ([`b0270deb`](https://github.com/soum91/switchyard/commit/b0270debf4758932b4f9b2325219b59f72b0f75a); `Switchyard/Router/RouterModel.swift`, `Switchyard/Router/RouterModels.swift`, `Switchyard/Router/RouterPages.swift`, and 5 more)
- Terminal: opaque view so text stops piling up; plugin v27 bounds Junction calls ([`72439490`](https://github.com/soum91/switchyard/commit/72439490ff27493f923d0a91756c97e2dc6d43f3); `Switchyard/Router/RouterTerminals.swift`, `router/switchyard`)
- Junction 1.3.5: side-by-side sources, 2.4 GHz kept for devices, beacon-loss health ([`d812b991`](https://github.com/soum91/switchyard/commit/d812b991d9ba8ef8b85bc019dd7d613e27d7d888); `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`, and 1 more)
- Router report script for Wi-Fi/Junction troubleshooting ([`0e97c66e`](https://github.com/soum91/switchyard/commit/0e97c66efe7aa061aff7a7d3144b52d5d010dbb3); `router/report.sh`)
- Router speed test: measure ping before the download (plugin v25) ([`5b9e95a7`](https://github.com/soum91/switchyard/commit/5b9e95a73cafa2013e53f5c844b8f0475fc5435a); `router/switchyard`)
- Speed test: Wi-Fi-only test between the phone and the router ([`13ee2f22`](https://github.com/soum91/switchyard/commit/13ee2f2208a9e4d54d737f97a9c923ae4f69b19b); `Switchyard/Router/RouterModel.swift`, `Switchyard/Router/RouterSpeed.swift`, `router/install.sh`)
- Speed test download fixed, router test falls back; Junction keeps a last source ([`0c413d1d`](https://github.com/soum91/switchyard/commit/0c413d1d55e85d3d29e1301f3d4d773aaead137e); `Switchyard/Router/RouterSpeed.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`, and 1 more)
- Speed test built in; Terminal connects to OpenWrt's Dropbear ([`a83c7e29`](https://github.com/soum91/switchyard/commit/a83c7e29c8a473265465b5d9bd94b008478b4897); `Switchyard/Router/RouterDashboard.swift`, `Switchyard/Router/RouterSpeed.swift`, `Switchyard/Router/RouterTerminals.swift`, and 1 more)
- Junction 1.3.3: stop rewriting routes every round ([`6fab6a2e`](https://github.com/soum91/switchyard/commit/6fab6a2edee6b124445311b31773f41ebd03d418); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`)
- Junction installer: send a User-Agent and stop failing silently ([`8a66e570`](https://github.com/soum91/switchyard/commit/8a66e570656ffbc7dba9a4f8520056322cedf7af); `packages/luci-app-junction/install.sh`)
- Junction 1.3.2: judge Wi-Fi sources by frame loss, not just signal ([`be961682`](https://github.com/soum91/switchyard/commit/be96168228158dbf8a085b6c3d804265f23f08ee); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`)
- Terminal: saved hosts list like Termius ([`c11da96e`](https://github.com/soum91/switchyard/commit/c11da96e62eb235bf429ea22488bce0187356365); `Switchyard/Router/RouterTerminals.swift`)
- Terminal: remember the SSH password in the Keychain; readable SSH errors ([`32011eec`](https://github.com/soum91/switchyard/commit/32011eec1e582b5bf11a57056b949311fec5b5bc); `Switchyard/Router/RouterTerminals.swift`)
- Junction 1.3.1: no flock dependency; rollback can't undo changes by mistake ([`4da8bcf1`](https://github.com/soum91/switchyard/commit/4da8bcf182beee2a61173d2af6d594cb6c7a9208); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.init`, `packages/luci-app-junction/files/junction.sh`)
- Router RPC: allow cellular so the dashboard works over Tailscale away from home ([`e26d2bb7`](https://github.com/soum91/switchyard/commit/e26d2bb7af51baee28d4fe36700bd14af9da3d14); `Switchyard/Router/Ubus.swift`)
- Junction 1.3: saved sources per radio, anchoring, auto-switch and change rollback; fix Drop below ([`d9d0b023`](https://github.com/soum91/switchyard/commit/d9d0b023c050f74e963b0407a3165d6f2afd0c21); `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.init`, and 2 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/lightsout-build-22...lightsout-build-31)

## [junction-build-31] - 2026-12-17

## Verified changes since junction-build-30

- Add custom dBm requests and removable RSSI cutoffs; firmware power caps remain ([`51d40405`](https://github.com/soum91/switchyard/commit/51d40405b4279dec10d4ddce24e5bd68a21789e6); `.github/workflows/build.yml`, `.github/workflows/packages.yml`, `Switchyard/Router/RouterModels.swift`, and 8 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-30...junction-build-31)

## Unreleased — power and RSSI controls

- Wi-Fi transmit power accepts custom whole dBm requests outside the driver-advertised picker list. The screen distinguishes requested power from driver-reported live power; this does not bypass firmware or kernel limits or establish a hardware maximum.
- Per-radio RSSI filter status and a Remove action disable OpenWrt's association/probe-request RSSI gates without changing channels, antennas or other Wi-Fi options (router plugin v29).
- Junction 1.3.7 accepts `min_signal=0` to disable RSSI-based source rejection. Switchyard has an explicit cutoff toggle; LuCI accepts 0 and thresholds from −120 to −40 dBm. Existing thresholds, packet-loss checks and link-failure handling are preserved until changed.
- Router and phone hardware testing remains unverified.

## [build-55] - 2026-12-17

## Verified changes since build-54

- Transmit power picker, Wi-Fi 6 options, high-priority devices, honest ping ([`b0270deb`](https://github.com/soum91/switchyard/commit/b0270debf4758932b4f9b2325219b59f72b0f75a); `Switchyard/Router/RouterModel.swift`, `Switchyard/Router/RouterModels.swift`, `Switchyard/Router/RouterPages.swift`, and 5 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-54...build-55)

## [junction-build-30] - 2026-12-17

## Verified changes since junction-build-29

- Transmit power picker, Wi-Fi 6 options, high-priority devices, honest ping ([`b0270deb`](https://github.com/soum91/switchyard/commit/b0270debf4758932b4f9b2325219b59f72b0f75a); `Switchyard/Router/RouterModel.swift`, `Switchyard/Router/RouterModels.swift`, `Switchyard/Router/RouterPages.swift`, and 5 more)
- Terminal: opaque view so text stops piling up; plugin v27 bounds Junction calls ([`72439490`](https://github.com/soum91/switchyard/commit/72439490ff27493f923d0a91756c97e2dc6d43f3); `Switchyard/Router/RouterTerminals.swift`, `router/switchyard`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-29...junction-build-30)

## [build-54] - 2026-12-16

## Verified changes since build-53

- Terminal: opaque view so text stops piling up; plugin v27 bounds Junction calls ([`72439490`](https://github.com/soum91/switchyard/commit/72439490ff27493f923d0a91756c97e2dc6d43f3); `Switchyard/Router/RouterTerminals.swift`, `router/switchyard`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-53...build-54)

## [build-53] - 2026-12-16

## Verified changes since build-52

- Junction 1.3.5: side-by-side sources, 2.4 GHz kept for devices, beacon-loss health ([`d812b991`](https://github.com/soum91/switchyard/commit/d812b991d9ba8ef8b85bc019dd7d613e27d7d888); `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`, and 1 more)
- Router report script for Wi-Fi/Junction troubleshooting ([`0e97c66e`](https://github.com/soum91/switchyard/commit/0e97c66efe7aa061aff7a7d3144b52d5d010dbb3); `router/report.sh`)
- Router speed test: measure ping before the download (plugin v25) ([`5b9e95a7`](https://github.com/soum91/switchyard/commit/5b9e95a73cafa2013e53f5c844b8f0475fc5435a); `router/switchyard`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-52...build-53)

## [junction-build-29] - 2026-12-16

## Verified changes since junction-build-28

- Junction 1.3.5: side-by-side sources, 2.4 GHz kept for devices, beacon-loss health ([`d812b991`](https://github.com/soum91/switchyard/commit/d812b991d9ba8ef8b85bc019dd7d613e27d7d888); `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`, and 1 more)
- Router report script for Wi-Fi/Junction troubleshooting ([`0e97c66e`](https://github.com/soum91/switchyard/commit/0e97c66efe7aa061aff7a7d3144b52d5d010dbb3); `router/report.sh`)
- Router speed test: measure ping before the download (plugin v25) ([`5b9e95a7`](https://github.com/soum91/switchyard/commit/5b9e95a73cafa2013e53f5c844b8f0475fc5435a); `router/switchyard`)
- Speed test: Wi-Fi-only test between the phone and the router ([`13ee2f22`](https://github.com/soum91/switchyard/commit/13ee2f2208a9e4d54d737f97a9c923ae4f69b19b); `Switchyard/Router/RouterModel.swift`, `Switchyard/Router/RouterSpeed.swift`, `router/install.sh`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-28...junction-build-29)

## [build-52] - 2026-12-15

## Verified changes since build-50

- Speed test: Wi-Fi-only test between the phone and the router ([`13ee2f22`](https://github.com/soum91/switchyard/commit/13ee2f2208a9e4d54d737f97a9c923ae4f69b19b); `Switchyard/Router/RouterModel.swift`, `Switchyard/Router/RouterSpeed.swift`, `router/install.sh`)
- Speed test download fixed, router test falls back; Junction keeps a last source ([`0c413d1d`](https://github.com/soum91/switchyard/commit/0c413d1d55e85d3d29e1301f3d4d773aaead137e); `Switchyard/Router/RouterSpeed.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`, and 1 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-50...build-52)

## [junction-build-28] - 2026-12-15

## Verified changes since junction-build-27

- Speed test download fixed, router test falls back; Junction keeps a last source ([`0c413d1d`](https://github.com/soum91/switchyard/commit/0c413d1d55e85d3d29e1301f3d4d773aaead137e); `Switchyard/Router/RouterSpeed.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`, and 1 more)
- Speed test built in; Terminal connects to OpenWrt's Dropbear ([`a83c7e29`](https://github.com/soum91/switchyard/commit/a83c7e29c8a473265465b5d9bd94b008478b4897); `Switchyard/Router/RouterDashboard.swift`, `Switchyard/Router/RouterSpeed.swift`, `Switchyard/Router/RouterTerminals.swift`, and 1 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-27...junction-build-28)

## [build-50] - 2026-12-15

## Verified changes since build-49

- Speed test built in; Terminal connects to OpenWrt's Dropbear ([`a83c7e29`](https://github.com/soum91/switchyard/commit/a83c7e29c8a473265465b5d9bd94b008478b4897); `Switchyard/Router/RouterDashboard.swift`, `Switchyard/Router/RouterSpeed.swift`, `Switchyard/Router/RouterTerminals.swift`, and 1 more)
- Junction 1.3.3: stop rewriting routes every round ([`6fab6a2e`](https://github.com/soum91/switchyard/commit/6fab6a2edee6b124445311b31773f41ebd03d418); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`)
- Junction installer: send a User-Agent and stop failing silently ([`8a66e570`](https://github.com/soum91/switchyard/commit/8a66e570656ffbc7dba9a4f8520056322cedf7af); `packages/luci-app-junction/install.sh`)
- Junction 1.3.2: judge Wi-Fi sources by frame loss, not just signal ([`be961682`](https://github.com/soum91/switchyard/commit/be96168228158dbf8a085b6c3d804265f23f08ee); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-49...build-50)

## [junction-build-27] - 2026-12-15

## Verified changes since junction-build-26

- Junction 1.3.3: stop rewriting routes every round ([`6fab6a2e`](https://github.com/soum91/switchyard/commit/6fab6a2edee6b124445311b31773f41ebd03d418); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-26...junction-build-27)

## [junction-build-26] - 2026-12-15

## Verified changes since junction-build-25

- Junction installer: send a User-Agent and stop failing silently ([`8a66e570`](https://github.com/soum91/switchyard/commit/8a66e570656ffbc7dba9a4f8520056322cedf7af); `packages/luci-app-junction/install.sh`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-25...junction-build-26)

## [junction-build-25] - 2026-12-15

## Verified changes since junction-build-24

- Junction 1.3.2: judge Wi-Fi sources by frame loss, not just signal ([`be961682`](https://github.com/soum91/switchyard/commit/be96168228158dbf8a085b6c3d804265f23f08ee); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`)
- Terminal: saved hosts list like Termius ([`c11da96e`](https://github.com/soum91/switchyard/commit/c11da96e62eb235bf429ea22488bce0187356365); `Switchyard/Router/RouterTerminals.swift`)
- Terminal: remember the SSH password in the Keychain; readable SSH errors ([`32011eec`](https://github.com/soum91/switchyard/commit/32011eec1e582b5bf11a57056b949311fec5b5bc); `Switchyard/Router/RouterTerminals.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-24...junction-build-25)

## [build-49] - 2026-12-15

## Verified changes since build-46

- Terminal: saved hosts list like Termius ([`c11da96e`](https://github.com/soum91/switchyard/commit/c11da96e62eb235bf429ea22488bce0187356365); `Switchyard/Router/RouterTerminals.swift`)
- Terminal: remember the SSH password in the Keychain; readable SSH errors ([`32011eec`](https://github.com/soum91/switchyard/commit/32011eec1e582b5bf11a57056b949311fec5b5bc); `Switchyard/Router/RouterTerminals.swift`)
- Junction 1.3.1: no flock dependency; rollback can't undo changes by mistake ([`4da8bcf1`](https://github.com/soum91/switchyard/commit/4da8bcf182beee2a61173d2af6d594cb6c7a9208); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.init`, `packages/luci-app-junction/files/junction.sh`)
- Router RPC: allow cellular so the dashboard works over Tailscale away from home ([`e26d2bb7`](https://github.com/soum91/switchyard/commit/e26d2bb7af51baee28d4fe36700bd14af9da3d14); `Switchyard/Router/Ubus.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-46...build-49)

## [junction-build-24] - 2026-12-15

## Verified changes since junction-build-23

- Junction 1.3.1: no flock dependency; rollback can't undo changes by mistake ([`4da8bcf1`](https://github.com/soum91/switchyard/commit/4da8bcf182beee2a61173d2af6d594cb6c7a9208); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.init`, `packages/luci-app-junction/files/junction.sh`)
- Router RPC: allow cellular so the dashboard works over Tailscale away from home ([`e26d2bb7`](https://github.com/soum91/switchyard/commit/e26d2bb7af51baee28d4fe36700bd14af9da3d14); `Switchyard/Router/Ubus.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-23...junction-build-24)

## [build-46] - 2026-12-10

## Verified changes since build-45

- Junction 1.3: saved sources per radio, anchoring, auto-switch and change rollback; fix Drop below ([`d9d0b023`](https://github.com/soum91/switchyard/commit/d9d0b023c050f74e963b0407a3165d6f2afd0c21); `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.init`, and 2 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-45...build-46)

## [junction-build-23] - 2026-12-10

## Verified changes since junction-build-22

- Junction 1.3: saved sources per radio, anchoring, auto-switch and change rollback; fix Drop below ([`d9d0b023`](https://github.com/soum91/switchyard/commit/d9d0b023c050f74e963b0407a3165d6f2afd0c21); `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.init`, and 2 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-22...junction-build-23)

## [build-45] - 2026-12-10

## Verified changes since build-44

- Junction: roll back to the pre-rewrite version and remove the Wi-Fi recovery watchdog ([`cc320e84`](https://github.com/soum91/switchyard/commit/cc320e84c9e42151aa3e1ee95605eaa022cd0e92); `.github/workflows/packages.yml`, `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, and 15 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-44...build-45)

## [lightsout-build-22] - 2026-12-10

## Verified changes since lightsout-build-21

- Junction: roll back to the pre-rewrite version and remove the Wi-Fi recovery watchdog ([`cc320e84`](https://github.com/soum91/switchyard/commit/cc320e84c9e42151aa3e1ee95605eaa022cd0e92); `.github/workflows/packages.yml`, `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, and 15 more)
- Add interactive local and Tailscale SSH terminals with host key verification ([`861f7b1d`](https://github.com/soum91/switchyard/commit/861f7b1d7e9dd6b68c1b5ce7a21154f94e328e4f); `Switchyard/App/SwitchyardApp.swift`, `Switchyard/Router/RouterTerminals.swift`, `project.yml`)
- Keep cancelled ASUS dashboard refreshes from reporting the router offline ([`a53ba2c9`](https://github.com/soum91/switchyard/commit/a53ba2c93d686d4cca9b3d844a356dba8f083fbc); `Switchyard/Router/RouterModel.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/lightsout-build-21...lightsout-build-22)

## [junction-build-22] - 2026-12-10

## Verified changes since junction-build-21

- Junction: roll back to the pre-rewrite version and remove the Wi-Fi recovery watchdog ([`cc320e84`](https://github.com/soum91/switchyard/commit/cc320e84c9e42151aa3e1ee95605eaa022cd0e92); `.github/workflows/packages.yml`, `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, and 15 more)
- Add interactive local and Tailscale SSH terminals with host key verification ([`861f7b1d`](https://github.com/soum91/switchyard/commit/861f7b1d7e9dd6b68c1b5ce7a21154f94e328e4f); `Switchyard/App/SwitchyardApp.swift`, `Switchyard/Router/RouterTerminals.swift`, `project.yml`)
- Keep cancelled ASUS dashboard refreshes from reporting the router offline ([`a53ba2c9`](https://github.com/soum91/switchyard/commit/a53ba2c93d686d4cca9b3d844a356dba8f083fbc); `Switchyard/Router/RouterModel.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-21...junction-build-22)

## [build-44] - 2026-12-10

## Verified changes since build-43

- Add interactive local and Tailscale SSH terminals with host key verification ([`861f7b1d`](https://github.com/soum91/switchyard/commit/861f7b1d7e9dd6b68c1b5ce7a21154f94e328e4f); `Switchyard/App/SwitchyardApp.swift`, `Switchyard/Router/RouterTerminals.swift`, `project.yml`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-43...build-44)

## [build-43] - 2026-12-10

## Verified changes since build-42

- Keep cancelled ASUS dashboard refreshes from reporting the router offline ([`a53ba2c9`](https://github.com/soum91/switchyard/commit/a53ba2c93d686d4cca9b3d844a356dba8f083fbc); `Switchyard/Router/RouterModel.swift`)
- Persist Junction source deletions and allow edits during recovery observation ([`1fa7e6f8`](https://github.com/soum91/switchyard/commit/1fa7e6f83acdc816931f8e237bcb4fc389cd9879); `.github/workflows/packages.yml`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/RECOVERY.md`, and 7 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-42...build-43)

## [lightsout-build-21] - 2026-12-09

## Verified changes since lightsout-build-12

- Persist Junction source deletions and allow edits during recovery observation ([`1fa7e6f8`](https://github.com/soum91/switchyard/commit/1fa7e6f83acdc816931f8e237bcb4fc389cd9879); `.github/workflows/packages.yml`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/RECOVERY.md`, and 7 more)
- Restore local router source controls and inactive profile removal ([`32b21c63`](https://github.com/soum91/switchyard/commit/32b21c63dbc20e2520fd6bc7ec0db8cdf904c66a); `Switchyard/Router/RouterSources.swift`, `Switchyard/Router/Ubus.swift`, `packages/luci-app-junction/Makefile`, and 7 more)
- Fix recovery on stock OpenWrt without optional timeout utility ([`7e59cb89`](https://github.com/soum91/switchyard/commit/7e59cb8957c9df6d9e36a92936331876f2f00b55); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/RECOVERY.md`, `packages/luci-app-junction/files/junction-recovery.sh`, and 4 more)
- Bound SDK downloads and allow recovery source installation ([`4b0ac692`](https://github.com/soum91/switchyard/commit/4b0ac6920d6f547e64e8bf52712651892c962bc9); `.github/workflows/packages.yml`, `packages/luci-app-junction/RECOVERY.md`, `packages/luci-app-junction/install.sh`, and 1 more)
- Add independent per-radio recovery and guard Junction wireless changes ([`efbbc651`](https://github.com/soum91/switchyard/commit/efbbc651591ca71c6b38a195a2ae30edfc624626); `.github/workflows/packages.yml`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/RECOVERY.md`, and 10 more)
- Never disable or reload wireless from Junction health monitoring ([`a00001d6`](https://github.com/soum91/switchyard/commit/a00001d60d982d05f24289f56edabf44defea962); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`, `scripts/test_junction_rotation.sh`)
- Restore dual-band scans with alternate interfaces and kernel BSS cache fallback ([`4ce925b5`](https://github.com/soum91/switchyard/commit/4ce925b531389372f462744cf278c9c8d0896e3b); `Switchyard/Router/RouterModels.swift`, `Switchyard/Router/RouterSources.swift`, `router/switchyard`, and 1 more)
- Fix ucode declaration order causing RPC v16 status rollback ([`527b034c`](https://github.com/soum91/switchyard/commit/527b034c7b939d6d505b9477b6fce49c8ec54083); `router/switchyard`, `scripts/test_discovery.py`)
- Decouple device discovery from router status polling and bound wireless reads ([`b35cee2a`](https://github.com/soum91/switchyard/commit/b35cee2a02bfdf9d5e65e2f9ae9d389752510ac8); `Switchyard/Router/RouterModel.swift`, `Switchyard/Router/RouterPages.swift`, `Switchyard/Router/RouterSources.swift`, and 5 more)
- Fix FlareStore three-component versioning and enforce source publication ([`d9cafaad`](https://github.com/soum91/switchyard/commit/d9cafaad3e3331e709863add8fa2952d538e5f7c); `.github/scripts/update-source.py`, `.github/workflows/build.yml`)
- Skip speed probes without eligible alternatives and fail closed on disabled rotation ([`6c113c77`](https://github.com/soum91/switchyard/commit/6c113c771b88797656230cfc6b513b5c989a066a); `packages/luci-app-junction/files/junction.sh`)
- Add global rotation triggers and measured-speed trial rollback ([`439c065d`](https://github.com/soum91/switchyard/commit/439c065d196a944ddfddaf66bff2cd35fc9a2ee5); `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.config`, and 4 more)
- Fix runtime rotation variable expansion and smoke test the loop ([`dded9da0`](https://github.com/soum91/switchyard/commit/dded9da03da51e568e502b4ec7016c7a6d7401f4); `packages/luci-app-junction/files/junction.sh`, `scripts/test_junction_rotation.sh`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/lightsout-build-12...lightsout-build-21)

## [junction-build-21] - 2026-12-09

## Verified changes since junction-build-20

- Persist Junction source deletions and allow edits during recovery observation ([`1fa7e6f8`](https://github.com/soum91/switchyard/commit/1fa7e6f83acdc816931f8e237bcb4fc389cd9879); `.github/workflows/packages.yml`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/RECOVERY.md`, and 7 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-20...junction-build-21)

## Junction 1.1.3 — persistent source edits

- Fixed private UCI commits for source changes and recovery. The old staging option silently skipped commits on OpenWrt.
- Allow deleting an active or standby source during recovery observation, preserve unrelated stations, and keep a cleared source list empty across installation. Saving a standby profile also works during observation.
- Exercise the shipped shell entry points against the native OpenWrt 25.12.5 UCI CLI, including simultaneous deletes and rollback. Physical router verification is pending.

## [junction-build-20] - 2026-12-09

## Verified changes since junction-build-15

- Restore local router source controls and inactive profile removal ([`32b21c63`](https://github.com/soum91/switchyard/commit/32b21c63dbc20e2520fd6bc7ec0db8cdf904c66a); `Switchyard/Router/RouterSources.swift`, `Switchyard/Router/Ubus.swift`, `packages/luci-app-junction/Makefile`, and 7 more)
- Fix recovery on stock OpenWrt without optional timeout utility ([`7e59cb89`](https://github.com/soum91/switchyard/commit/7e59cb8957c9df6d9e36a92936331876f2f00b55); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/RECOVERY.md`, `packages/luci-app-junction/files/junction-recovery.sh`, and 4 more)
- Bound SDK downloads and allow recovery source installation ([`4b0ac692`](https://github.com/soum91/switchyard/commit/4b0ac6920d6f547e64e8bf52712651892c962bc9); `.github/workflows/packages.yml`, `packages/luci-app-junction/RECOVERY.md`, `packages/luci-app-junction/install.sh`, and 1 more)
- Add independent per-radio recovery and guard Junction wireless changes ([`efbbc651`](https://github.com/soum91/switchyard/commit/efbbc651591ca71c6b38a195a2ae30edfc624626); `.github/workflows/packages.yml`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/RECOVERY.md`, and 10 more)
- Never disable or reload wireless from Junction health monitoring ([`a00001d6`](https://github.com/soum91/switchyard/commit/a00001d60d982d05f24289f56edabf44defea962); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`, `scripts/test_junction_rotation.sh`)
- Restore dual-band scans with alternate interfaces and kernel BSS cache fallback ([`4ce925b5`](https://github.com/soum91/switchyard/commit/4ce925b531389372f462744cf278c9c8d0896e3b); `Switchyard/Router/RouterModels.swift`, `Switchyard/Router/RouterSources.swift`, `router/switchyard`, and 1 more)
- Fix ucode declaration order causing RPC v16 status rollback ([`527b034c`](https://github.com/soum91/switchyard/commit/527b034c7b939d6d505b9477b6fce49c8ec54083); `router/switchyard`, `scripts/test_discovery.py`)
- Decouple device discovery from router status polling and bound wireless reads ([`b35cee2a`](https://github.com/soum91/switchyard/commit/b35cee2a02bfdf9d5e65e2f9ae9d389752510ac8); `Switchyard/Router/RouterModel.swift`, `Switchyard/Router/RouterPages.swift`, `Switchyard/Router/RouterSources.swift`, and 5 more)
- Fix FlareStore three-component versioning and enforce source publication ([`d9cafaad`](https://github.com/soum91/switchyard/commit/d9cafaad3e3331e709863add8fa2952d538e5f7c); `.github/scripts/update-source.py`, `.github/workflows/build.yml`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-15...junction-build-20)

## [build-42] - 2026-12-09

## Verified changes since build-41

- Restore local router source controls and inactive profile removal ([`32b21c63`](https://github.com/soum91/switchyard/commit/32b21c63dbc20e2520fd6bc7ec0db8cdf904c66a); `Switchyard/Router/RouterSources.swift`, `Switchyard/Router/Ubus.swift`, `packages/luci-app-junction/Makefile`, and 7 more)
- Fix recovery on stock OpenWrt without optional timeout utility ([`7e59cb89`](https://github.com/soum91/switchyard/commit/7e59cb8957c9df6d9e36a92936331876f2f00b55); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/RECOVERY.md`, `packages/luci-app-junction/files/junction-recovery.sh`, and 4 more)
- Bound SDK downloads and allow recovery source installation ([`4b0ac692`](https://github.com/soum91/switchyard/commit/4b0ac6920d6f547e64e8bf52712651892c962bc9); `.github/workflows/packages.yml`, `packages/luci-app-junction/RECOVERY.md`, `packages/luci-app-junction/install.sh`, and 1 more)
- Add independent per-radio recovery and guard Junction wireless changes ([`efbbc651`](https://github.com/soum91/switchyard/commit/efbbc651591ca71c6b38a195a2ae30edfc624626); `.github/workflows/packages.yml`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/RECOVERY.md`, and 10 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-41...build-42)

## Unreleased — source editing and local router connectivity

- Keep direct requests to private LAN routers on a dedicated Wi-Fi session, wait briefly for connectivity during handover, and preserve cancellation. Mutation requests are never automatically replayed.
- Keep failed source edits/removals open with visible errors; prevent duplicate submissions and silent saves when configuration is missing. Mark failed refreshes as stale and remove the unsupported Parallel option from the source picker.
- Build RPC v20 source rows from saved profiles even while the daemon restarts, removing obsolete cached rows and taking enabled flags from current configuration.
- Junction 1.1.2 removes disabled managed profiles under the independent recovery lock without requiring a healthy AP or reloading Wi-Fi. Active-source changes retain protected recovery. Pending edits and unsaved configuration block inactive removal.
- Device connectivity, source editing, and automatic recovery still require physical verification. CI validates compilation; host simulations validate the inactive-profile removal and recovery paths.

## Unreleased — recovery on stock OpenWrt BusyBox

- Replace the optional external `timeout` utility with a self-contained bounded command runner. Stock OpenWrt disables the BusyBox timeout applet by default; its absence previously left a live watchdog unable to observe AP health or create snapshots.
- Add per-radio observation state to recovery status so unavailable checks, DFS waits, health and blocked snapshots are distinguishable from service liveness. Source installation now verifies the recovery heartbeat before reporting success, and first-start Junction setup avoids an unnecessary stop of a nonexistent service.
- Add regression coverage for a missing timeout applet, command exit codes and forced termination of a command that ignores SIGTERM. Physical readiness must still be checked after the update.

## Unreleased — reliable Junction installation and SDK downloads

- Restrict APK selection to recovery-capable Junction 1.1 releases and add `JUNCTION_SOURCE_ONLY=1` for staged source installs while packaging is unavailable. Three installer simulations verify old APK exclusion, new APK selection, and forced-source behavior.
- Use OpenWrt's CI CDN endpoint for SDK downloads, add IPv4/connect/transfer/stall limits and retries, and verify the SDK archive against its published SHA256. Superseded package builds are cancelled to avoid stale releases.

## Unreleased — Junction 1.1: independent Wi-Fi recovery

- Add a separate boot-enabled, procd-supervised recovery service. Expected-on APs missing for 60 seconds receive a radio-specific startup request; failed protected Junction edits restore a private per-radio snapshot. Persistent failures use a bounded AP-only fallback that pauses upstream clients on that radio and stops Junction/rotation.
- Guard source add/remove/toggle and automatic rotation, and route Switchyard RPC v19 source toggles through the guarded backend. Block parallel source activation. Preserve intentional disables, external wireless edits, credentials, list options, and the unaffected radio; pause timing during unknown RPC state and DFS CAC.
- Add LuCI recovery state, a confirmed manual local Wi-Fi rescue action, and installed Junction package version. Stage source installer downloads before replacement and remove installation-time changes to unrelated WireGuard interfaces.
- Add executable recovery simulations to package CI alongside rotation and installed-version checks. Physical ASUS recovery and phone UI behavior remain unverified; see `packages/luci-app-junction/RECOVERY.md` for timing, fallback behavior, and limits.

## [build-41] - 2026-12-08

## Verified changes since build-40

- Never disable or reload wireless from Junction health monitoring ([`a00001d6`](https://github.com/soum91/switchyard/commit/a00001d60d982d05f24289f56edabf44defea962); `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`, `scripts/test_junction_rotation.sh`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-40...build-41)

## Unreleased — preserve upstreams during health checks

- Remove the 90-second automatic disable/reload behavior for managed sources. Health monitoring marks a link unavailable without changing its saved enabled state or reloading Wi-Fi, including after a daemon restart. A lost link remains eligible for netifd reconnection.
- Explicit source edits and opt-in rotation retain their existing behavior. Physical diagnosis of the reported radio outage remains pending; already-disabled sources are not silently re-enabled.

## [build-40] - 2026-12-08

## Verified changes since build-38

- Restore dual-band scans with alternate interfaces and kernel BSS cache fallback ([`4ce925b5`](https://github.com/soum91/switchyard/commit/4ce925b531389372f462744cf278c9c8d0896e3b); `Switchyard/Router/RouterModels.swift`, `Switchyard/Router/RouterSources.swift`, `router/switchyard`, and 1 more)
- Fix ucode declaration order causing RPC v16 status rollback ([`527b034c`](https://github.com/soum91/switchyard/commit/527b034c7b939d6d505b9477b6fce49c8ec54083); `router/switchyard`, `scripts/test_discovery.py`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-38...build-40)

## Unreleased — dual-band source scan recovery

- RPC v18 uses a shell watchdog if OpenWrt lacks timeout, tries the selected radio's alternate AP/STA interface after an empty live scan, and falls back to recent kernel BSS cache entries. Filter the router's own APs and show cached results explicitly in iOS. No channel, regulatory, station or routing settings are modified by scanning.
- Actual scan availability on the ASUS and fallback execution still require device validation; a driver can reject live scans on an occupied radio.

## [build-38] - 2026-12-08

## Verified changes since build-37

- Decouple device discovery from router status polling and bound wireless reads ([`b35cee2a`](https://github.com/soum91/switchyard/commit/b35cee2a02bfdf9d5e65e2f9ae9d389752510ac8); `Switchyard/Router/RouterModel.swift`, `Switchyard/Router/RouterPages.swift`, `Switchyard/Router/RouterSources.swift`, and 5 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-37...build-38)

## [build-39] - 2026-12-08

## Verified changes since build-37

- Fix ucode declaration order causing RPC v16 status rollback ([`527b034c`](https://github.com/soum91/switchyard/commit/527b034c7b939d6d505b9477b6fce49c8ec54083); `router/switchyard`, `scripts/test_discovery.py`)
- Decouple device discovery from router status polling and bound wireless reads ([`b35cee2a`](https://github.com/soum91/switchyard/commit/b35cee2a02bfdf9d5e65e2f9ae9d389752510ac8); `Switchyard/Router/RouterModel.swift`, `Switchyard/Router/RouterPages.swift`, `Switchyard/Router/RouterSources.swift`, and 5 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-37...build-39)

## Unreleased — RPC v17 installation repair

- Move readTrim before cachedClientCount to satisfy ucode's declaration order. The v16 installer correctly rolled back on the owner's ASUS when the status call encountered an undeclared helper. Add a declaration-order regression check. No network configuration changes; on-device verification pending.

## Unreleased — router RPC responsiveness

- RPC v16 removes full client discovery from dashboard status polling. Associated-client counts are collected by a throttled background worker, and Junction state is read directly from its atomic status file. Unknown/stale counts are not treated as zero.
- Device fingerprinting, mDNS and SSDP discovery now run only on explicit identification refresh; ordinary client refreshes reuse matching cached metadata. Added bounded read-only wireless queries, nonoverlapping dashboard refreshes, and slower Sources/Devices polling. Removed misleading reboot advice on RPC timeouts.
- No Wi-Fi, source, MAC address or routing configuration changes. Actual router responsiveness and worker execution need device validation.

## [build-37] - 2026-12-07

## Verified changes since build-36

- Fix FlareStore three-component versioning and enforce source publication ([`d9cafaad`](https://github.com/soum91/switchyard/commit/d9cafaad3e3331e709863add8fa2952d538e5f7c); `.github/scripts/update-source.py`, `.github/workflows/build.yml`)
- Skip speed probes without eligible alternatives and fail closed on disabled rotation ([`6c113c77`](https://github.com/soum91/switchyard/commit/6c113c771b88797656230cfc6b513b5c989a066a); `packages/luci-app-junction/files/junction.sh`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-36...build-37)

## Unreleased — FlareStore version compatibility

- Package future iOS builds using three-component major.minor.build version strings (e.g. 1.0.37) instead of 1.0.0.37, so clients comparing only three components can detect updates. Keep the actual package metadata, release and feed aligned. Existing build 36 remains unchanged.
- Sort source versions by build number to prevent late CI jobs from reverting the feed's latest entry; fail the release workflow if publishing the feed fails after retries. Physical FlareStore refresh remains unverified.

## [junction-build-15] - 2026-12-07

## Verified changes since junction-build-13

- Skip speed probes without eligible alternatives and fail closed on disabled rotation ([`6c113c77`](https://github.com/soum91/switchyard/commit/6c113c771b88797656230cfc6b513b5c989a066a); `packages/luci-app-junction/files/junction.sh`)
- Add global rotation triggers and measured-speed trial rollback ([`439c065d`](https://github.com/soum91/switchyard/commit/439c065d196a944ddfddaf66bff2cd35fc9a2ee5); `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.config`, and 4 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-13...junction-build-15)

## [build-36] - 2026-12-07

## Verified changes since build-35

- Add global rotation triggers and measured-speed trial rollback ([`439c065d`](https://github.com/soum91/switchyard/commit/439c065d196a944ddfddaf66bff2cd35fc9a2ee5); `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.config`, and 4 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-35...build-36)

## [lightsout-build-12] - 2026-12-07

## Verified changes since lightsout-build-7

- Add opt-in automatic upstream rotation with anchor protection and cooldown ([`44a0a98f`](https://github.com/soum91/switchyard/commit/44a0a98ffd6c1e5b7ab54bdbafd9bdbce1c5f5df); `.github/workflows/packages.yml`, `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, and 3 more)
- Keep anchor route stable and bound multi-source routing shares ([`4223d973`](https://github.com/soum91/switchyard/commit/4223d973c4986386d3ffe4f6ce037a69754a117c); `packages/luci-app-junction/files/junction.sh`, `router/switchyard`)
- Support anchored upstreams and validated same-channel parallel sources ([`952231a7`](https://github.com/soum91/switchyard/commit/952231a7536f1420e33fde6d3846f3b7ceef45f4); `.github/workflows/build.yml`, `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, and 2 more)
- Repair source picker and add explicit occupied-radio upstream switching ([`ac2c43dd`](https://github.com/soum91/switchyard/commit/ac2c43dd162f594cffd644a68f520a02474e4214); `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`, and 1 more)
- Fix stale gateway monitoring, preserve uplink recovery and expose radio scan/power controls ([`7c1da8d8`](https://github.com/soum91/switchyard/commit/7c1da8d85d977c4aeccfe7161832f094e07b33c9); `Switchyard/Router/RouterPages.swift`, `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, and 3 more)
- Fix dashboard regression: scope uplink filter to AP discovery; validate router RPCs and rollback installer failures ([`5bb82fce`](https://github.com/soum91/switchyard/commit/5bb82fce13e45bc4da2044ee6e4be1286c122cbd); `README.md`, `router/install.sh`, `router/switchyard`)
- Separate verified local AP associations from cached/upstream neighbors; refresh client list and fix CI compile failure ([`7dc939e7`](https://github.com/soum91/switchyard/commit/7dc939e7e7d8da39ae9a1190120bc6fb9584d370); `.github/workflows/build.yml`, `README.md`, `Switchyard/Router/RouterModel.swift`, and 3 more)
- Add optional DHCP/Wi-Fi fingerprinting and LAN SSDP discovery; verify across all APs ([`63670357`](https://github.com/soum91/switchyard/commit/63670357cf57c14d74845eb54088ee0c252ff0cb); `.github/workflows/build.yml`, `README.md`, `Switchyard/App/DeviceNames.swift`, and 7 more)
- Fix client association classification and verify Kick; refresh IEEE vendor data and infer Bonjour device types ([`55c6dfff`](https://github.com/soum91/switchyard/commit/55c6dfff75071506652ea1b666ea02499c5790c4); `.github/workflows/build.yml`, `README.md`, `Switchyard/App/DeviceNames.swift`, and 5 more)
- Devices: guess the maker from the MAC address, flag private Wi-Fi addresses, and add per-device nicknames ([`207f93c4`](https://github.com/soum91/switchyard/commit/207f93c4cf0556da8616e4b7377dbf0500a62e09); `Switchyard/App/DeviceNames.swift`, `Switchyard/Resources/oui.txt`, `Switchyard/Router/RouterModel.swift`, and 2 more)
- TP-Link: drive newer firmware through its own page (invisible web view) ([`ea730821`](https://github.com/soum91/switchyard/commit/ea7308213930b16d0aab991e5182d59c2040f43a); `Switchyard/TPLink/TPLinkClient.swift`, `Switchyard/TPLink/TPWebBridge.swift`)
- TP-Link: 'Get the router's web code (no login)' on the setup screen ([`0b2d14a3`](https://github.com/soum91/switchyard/commit/0b2d14a31c7c37d460f2f79f929301a8f49bd9a5); `Switchyard/App/SetupViews.swift`, `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: fewer login attempts per connect (avoid the router's lockout) ([`0295a1f9`](https://github.com/soum91/switchyard/commit/0295a1f9faef3303b909c858c0db9bfe749c26ed); `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: support the newer signing scheme (SHA-256, RSA-OAEP login, HMAC-SHA256 requests) ([`f06c2ff4`](https://github.com/soum91/switchyard/commit/f06c2ff4f2960449fa138c5b9662ce66771f11e6); `Switchyard/TPLink/TPCrypto.swift`, `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: try operation only in the encrypted body, as the TL-WR1502X's page does ([`f30f860b`](https://github.com/soum91/switchyard/commit/f30f860bfdb2c4d29d9a73302f5edb92f1e3e9c5); `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: Diagnose from the setup screen when login gives no working session ([`115879e7`](https://github.com/soum91/switchyard/commit/115879e762fcbb0ace46f42b0c7a48cfe2321380); `Switchyard/App/SetupViews.swift`, `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: native dashboard for TL-WR1502X in repeater mode ([`7ae293b0`](https://github.com/soum91/switchyard/commit/7ae293b090fcf847b58579a07f3fa925cee0c926); `Switchyard/App/SetupViews.swift`, `Switchyard/App/SwitchyardApp.swift`, `Switchyard/TPLink/TPLinkClient.swift`, and 2 more)
- TP-Link: note which pages the router's own interface uses ([`17b6b784`](https://github.com/soum91/switchyard/commit/17b6b784e3c36de377e2d0a798b23f86424f8763); `Switchyard/TPLink/TPCapture.swift`, `Switchyard/TPLink/TPWebView.swift`)
- TP-Link: open the router's own page in Switchyard by default ([`42a972e4`](https://github.com/soum91/switchyard/commit/42a972e48e28138bf389101982ac6d80f9315857); `Switchyard/App/SetupViews.swift`, `Switchyard/App/SwitchyardApp.swift`, `Switchyard/App/Vault.swift`, and 2 more)
- TP-Link: show why the dashboard is empty; fix squished loading screen ([`94428b6b`](https://github.com/soum91/switchyard/commit/94428b6b2b0536f3c2f9af00379a2f045ceb2dc1); `Switchyard/TPLink/TPLinkClient.swift`, `Switchyard/TPLink/TPLinkViews.swift`)
- TP-Link: account name field at setup (TL-WR1502X signs in with name + password) ([`f09502d0`](https://github.com/soum91/switchyard/commit/f09502d059c275760543e81d6de4fb9284e0c2e2); `Switchyard/App/SetupViews.swift`, `Switchyard/App/SwitchyardApp.swift`, `Switchyard/App/Vault.swift`, and 2 more)
- TP-Link diagnosis: trace both login names, follow lazy-loaded UI chunks, include request code ([`fd8fc783`](https://github.com/soum91/switchyard/commit/fd8fc78304eac853fd9048ab9308250048118c03); `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: decrypt bare encrypted replies; diagnosis tries request styles ([`f4b6910a`](https://github.com/soum91/switchyard/commit/f4b6910a2683062a3b7f12b4cb6969caee15d5de); `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: add Diagnose this router (read-only page discovery with checked Copy, Share, Save) ([`12f3fa08`](https://github.com/soum91/switchyard/commit/12f3fa0896122580e72d50743b392eca195bf43c); `Switchyard/App/DiagnosticReport.swift`, `Switchyard/TPLink/TPLinkClient.swift`, `Switchyard/TPLink/TPLinkViews.swift`)
- TP-Link: log in to travel routers in repeater mode (TL-WR1502X) ([`44274103`](https://github.com/soum91/switchyard/commit/44274103801b5601693984ccfc92588867cefced); `Switchyard/App/SetupViews.swift`, `Switchyard/TPLink/TPLinkClient.swift`)
- Internet sources: always show Add a source, and say which radio is taken by what ([`62bbd94e`](https://github.com/soum91/switchyard/commit/62bbd94eabeacb1c7755b68e929da39b5ec85035); `Switchyard/Router/RouterSources.swift`)
- Enforce visible installed version/build across app releases ([`c21e9773`](https://github.com/soum91/switchyard/commit/c21e9773996ba4142fe91bea3c9764668dbb6093); `.github/workflows/build.yml`, `.github/workflows/version-ui.yml`, `scripts/check_version_ui.py`, and 1 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/lightsout-build-7...lightsout-build-12)

## [junction-build-13] - 2026-12-07

## Verified changes since junction-build-12

- Fix runtime rotation variable expansion and smoke test the loop ([`dded9da0`](https://github.com/soum91/switchyard/commit/dded9da03da51e568e502b4ec7016c7a6d7401f4); `packages/luci-app-junction/files/junction.sh`, `scripts/test_junction_rotation.sh`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-12...junction-build-13)

## [junction-build-12] - 2026-12-07

## Verified changes since junction-build-11

- Add opt-in automatic upstream rotation with anchor protection and cooldown ([`44a0a98f`](https://github.com/soum91/switchyard/commit/44a0a98ffd6c1e5b7ab54bdbafd9bdbce1c5f5df); `.github/workflows/packages.yml`, `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, and 3 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-11...junction-build-12)

## Unreleased — global rotation triggers

- Added global Disabled, Failure only, Low speed or failure, and Fully automatic modes to router RPC v15, iOS and LuCI. Existing installations default to Disabled until explicitly enabled; changing the RPC trigger does not restart routing or Wi-Fi.
- Speed mode measures a bounded HTTPS download bound to an eligible source IP (requires curl and an available measurement endpoint), requires two low samples, and verifies a trial replacement before keeping it; reverts slower or unverified trials. Defaults: 10 Mbps, 300-second sample interval, maximum 2 MB per probe. Anchor and radio concurrency restrictions still apply.
- Added parser, threshold and global-disable regression checks. Endpoint access, actual throughput and switch/rollback on hardware remain unverified.

## [build-35] - 2026-12-07

## Verified changes since build-34

- Fix runtime rotation variable expansion and smoke test the loop ([`dded9da0`](https://github.com/soum91/switchyard/commit/dded9da03da51e568e502b4ec7016c7a6d7401f4); `packages/luci-app-junction/files/junction.sh`, `scripts/test_junction_rotation.sh`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-34...build-35)

## [build-34] - 2026-12-07

## Verified changes since build-33

- Add opt-in automatic upstream rotation with anchor protection and cooldown ([`44a0a98f`](https://github.com/soum91/switchyard/commit/44a0a98ffd6c1e5b7ab54bdbafd9bdbce1c5f5df); `.github/workflows/packages.yml`, `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, and 3 more)
- Keep anchor route stable and bound multi-source routing shares ([`4223d973`](https://github.com/soum91/switchyard/commit/4223d973c4986386d3ffe4f6ce037a69754a117c); `packages/luci-app-junction/files/junction.sh`, `router/switchyard`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-33...build-34)

## Unreleased — automatic upstream rotation

- Opt-in managed profiles can enter a rotation pool; Junction scans eligible radios every 60 seconds, retries failed candidates after cooldown, and requires a sustained 12 dB RSSI advantage for healthy-source switches. Existing profiles remain unchanged until opted in.
- Never automatically rotate a radio with an anchor, unmanaged station or multiple active stations. Added standby status and rotation controls in the iOS app (router RPC v14). Rotation uses RSSI and existing active-link health, not unmeasured standby latency or throughput.
- Router hardware verification pending. A radio reload can briefly interrupt local Wi-Fi; no claim of hitless switching.

## [junction-build-11] - 2026-12-06

## Verified changes since junction-build-10

- Keep anchor route stable and bound multi-source routing shares ([`4223d973`](https://github.com/soum91/switchyard/commit/4223d973c4986386d3ffe4f6ce037a69754a117c); `packages/luci-app-junction/files/junction.sh`, `router/switchyard`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-10...junction-build-11)

## [junction-build-10] - 2026-12-06

## Verified changes since junction-build-9

- Support anchored upstreams and validated same-channel parallel sources ([`952231a7`](https://github.com/soum91/switchyard/commit/952231a7536f1420e33fde6d3846f3b7ceef45f4); `.github/workflows/build.yml`, `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, and 2 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-9...junction-build-10)

## [build-33] - 2026-12-06

## Verified changes since build-32

- Support anchored upstreams and validated same-channel parallel sources ([`952231a7`](https://github.com/soum91/switchyard/commit/952231a7536f1420e33fde6d3846f3b7ceef45f4); `.github/workflows/build.yml`, `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, and 2 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-32...build-33)

## Unreleased — anchored and parallel upstreams

- Anchor healthy sources for main-route preference, preserve them against replacement and low-RSSI-only rejection, and retain existing weighted spreading across healthy links.
- Add concurrent stations on occupied radios only after live same-channel and driver-interface-combination validation; pin the scanned BSSID. Add disabled saved profiles without activating Wi-Fi. Limit configuration to 32 sources and extend routing cleanup accordingly.
- Allocate exactly 100 routing buckets even above ten active sources; keep the first healthy configured anchor as the main route. Reload network/firewall when activating a saved profile.
- Expose anchor, parallel, replace and save modes in iOS. Actual multi-STA throughput and connectivity on the MT7981 remain unverified; channel changes can disrupt shared-radio links.

## [build-32] - 2026-12-06

## Verified changes since build-31

- Repair source picker and add explicit occupied-radio upstream switching ([`ac2c43dd`](https://github.com/soum91/switchyard/commit/ac2c43dd162f594cffd644a68f520a02474e4214); `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`, and 1 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-31...build-32)

## [junction-build-9] - 2026-12-06

## Verified changes since junction-build-8

- Repair source picker and add explicit occupied-radio upstream switching ([`ac2c43dd`](https://github.com/soum91/switchyard/commit/ac2c43dd162f594cffd644a68f520a02474e4214); `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, `packages/luci-app-junction/files/junction.sh`, and 1 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-8...junction-build-9)

## Unreleased — source picker repair

- Enable Connect on a free radio and expose an explicit confirmed Switch action on occupied radios; show errors inside the sheet and clear stale scan selections when changing bands.
- Router RPC v12 and Junction accept an explicitly named existing upstream for replacement; reject stale or ambiguous requests, preserve the old wireless profile, and disable only its matching source entries. No live router configuration was modified by this commit.
- Physical device verification pending.

## [junction-build-8] - 2026-12-06

## Verified changes since junction-build-7

- Fix stale gateway monitoring, preserve uplink recovery and expose radio scan/power controls ([`7c1da8d8`](https://github.com/soum91/switchyard/commit/7c1da8d85d977c4aeccfe7161832f094e07b33c9); `Switchyard/Router/RouterPages.swift`, `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, and 3 more)
- Fix dashboard regression: scope uplink filter to AP discovery; validate router RPCs and rollback installer failures ([`5bb82fce`](https://github.com/soum91/switchyard/commit/5bb82fce13e45bc4da2044ee6e4be1286c122cbd); `README.md`, `router/install.sh`, `router/switchyard`)
- Separate verified local AP associations from cached/upstream neighbors; refresh client list and fix CI compile failure ([`7dc939e7`](https://github.com/soum91/switchyard/commit/7dc939e7e7d8da39ae9a1190120bc6fb9584d370); `.github/workflows/build.yml`, `README.md`, `Switchyard/Router/RouterModel.swift`, and 3 more)
- Add optional DHCP/Wi-Fi fingerprinting and LAN SSDP discovery; verify across all APs ([`63670357`](https://github.com/soum91/switchyard/commit/63670357cf57c14d74845eb54088ee0c252ff0cb); `.github/workflows/build.yml`, `README.md`, `Switchyard/App/DeviceNames.swift`, and 7 more)
- Fix client association classification and verify Kick; refresh IEEE vendor data and infer Bonjour device types ([`55c6dfff`](https://github.com/soum91/switchyard/commit/55c6dfff75071506652ea1b666ea02499c5790c4); `.github/workflows/build.yml`, `README.md`, `Switchyard/App/DeviceNames.swift`, and 5 more)
- Devices: guess the maker from the MAC address, flag private Wi-Fi addresses, and add per-device nicknames ([`207f93c4`](https://github.com/soum91/switchyard/commit/207f93c4cf0556da8616e4b7377dbf0500a62e09); `Switchyard/App/DeviceNames.swift`, `Switchyard/Resources/oui.txt`, `Switchyard/Router/RouterModel.swift`, and 2 more)
- TP-Link: drive newer firmware through its own page (invisible web view) ([`ea730821`](https://github.com/soum91/switchyard/commit/ea7308213930b16d0aab991e5182d59c2040f43a); `Switchyard/TPLink/TPLinkClient.swift`, `Switchyard/TPLink/TPWebBridge.swift`)
- TP-Link: 'Get the router's web code (no login)' on the setup screen ([`0b2d14a3`](https://github.com/soum91/switchyard/commit/0b2d14a31c7c37d460f2f79f929301a8f49bd9a5); `Switchyard/App/SetupViews.swift`, `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: fewer login attempts per connect (avoid the router's lockout) ([`0295a1f9`](https://github.com/soum91/switchyard/commit/0295a1f9faef3303b909c858c0db9bfe749c26ed); `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: support the newer signing scheme (SHA-256, RSA-OAEP login, HMAC-SHA256 requests) ([`f06c2ff4`](https://github.com/soum91/switchyard/commit/f06c2ff4f2960449fa138c5b9662ce66771f11e6); `Switchyard/TPLink/TPCrypto.swift`, `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: try operation only in the encrypted body, as the TL-WR1502X's page does ([`f30f860b`](https://github.com/soum91/switchyard/commit/f30f860bfdb2c4d29d9a73302f5edb92f1e3e9c5); `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: Diagnose from the setup screen when login gives no working session ([`115879e7`](https://github.com/soum91/switchyard/commit/115879e762fcbb0ace46f42b0c7a48cfe2321380); `Switchyard/App/SetupViews.swift`, `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: native dashboard for TL-WR1502X in repeater mode ([`7ae293b0`](https://github.com/soum91/switchyard/commit/7ae293b090fcf847b58579a07f3fa925cee0c926); `Switchyard/App/SetupViews.swift`, `Switchyard/App/SwitchyardApp.swift`, `Switchyard/TPLink/TPLinkClient.swift`, and 2 more)
- TP-Link: note which pages the router's own interface uses ([`17b6b784`](https://github.com/soum91/switchyard/commit/17b6b784e3c36de377e2d0a798b23f86424f8763); `Switchyard/TPLink/TPCapture.swift`, `Switchyard/TPLink/TPWebView.swift`)
- TP-Link: open the router's own page in Switchyard by default ([`42a972e4`](https://github.com/soum91/switchyard/commit/42a972e48e28138bf389101982ac6d80f9315857); `Switchyard/App/SetupViews.swift`, `Switchyard/App/SwitchyardApp.swift`, `Switchyard/App/Vault.swift`, and 2 more)
- TP-Link: show why the dashboard is empty; fix squished loading screen ([`94428b6b`](https://github.com/soum91/switchyard/commit/94428b6b2b0536f3c2f9af00379a2f045ceb2dc1); `Switchyard/TPLink/TPLinkClient.swift`, `Switchyard/TPLink/TPLinkViews.swift`)
- TP-Link: account name field at setup (TL-WR1502X signs in with name + password) ([`f09502d0`](https://github.com/soum91/switchyard/commit/f09502d059c275760543e81d6de4fb9284e0c2e2); `Switchyard/App/SetupViews.swift`, `Switchyard/App/SwitchyardApp.swift`, `Switchyard/App/Vault.swift`, and 2 more)
- TP-Link diagnosis: trace both login names, follow lazy-loaded UI chunks, include request code ([`fd8fc783`](https://github.com/soum91/switchyard/commit/fd8fc78304eac853fd9048ab9308250048118c03); `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: decrypt bare encrypted replies; diagnosis tries request styles ([`f4b6910a`](https://github.com/soum91/switchyard/commit/f4b6910a2683062a3b7f12b4cb6969caee15d5de); `Switchyard/TPLink/TPLinkClient.swift`)
- TP-Link: add Diagnose this router (read-only page discovery with checked Copy, Share, Save) ([`12f3fa08`](https://github.com/soum91/switchyard/commit/12f3fa0896122580e72d50743b392eca195bf43c); `Switchyard/App/DiagnosticReport.swift`, `Switchyard/TPLink/TPLinkClient.swift`, `Switchyard/TPLink/TPLinkViews.swift`)
- TP-Link: log in to travel routers in repeater mode (TL-WR1502X) ([`44274103`](https://github.com/soum91/switchyard/commit/44274103801b5601693984ccfc92588867cefced); `Switchyard/App/SetupViews.swift`, `Switchyard/TPLink/TPLinkClient.swift`)
- Internet sources: always show Add a source, and say which radio is taken by what ([`62bbd94e`](https://github.com/soum91/switchyard/commit/62bbd94eabeacb1c7755b68e929da39b5ec85035); `Switchyard/Router/RouterSources.swift`)
- Enforce visible installed version/build across app releases ([`c21e9773`](https://github.com/soum91/switchyard/commit/c21e9773996ba4142fe91bea3c9764668dbb6093); `.github/workflows/build.yml`, `.github/workflows/version-ui.yml`, `scripts/check_version_ui.py`, and 1 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/junction-build-7...junction-build-8)

## [build-31] - 2026-12-06

## Verified changes since build-30

- Fix stale gateway monitoring, preserve uplink recovery and expose radio scan/power controls ([`7c1da8d8`](https://github.com/soum91/switchyard/commit/7c1da8d85d977c4aeccfe7161832f094e07b33c9); `Switchyard/Router/RouterPages.swift`, `Switchyard/Router/RouterSources.swift`, `packages/luci-app-junction/Makefile`, and 3 more)
- Fix dashboard regression: scope uplink filter to AP discovery; validate router RPCs and rollback installer failures ([`5bb82fce`](https://github.com/soum91/switchyard/commit/5bb82fce13e45bc4da2044ee6e4be1286c122cbd); `README.md`, `router/install.sh`, `router/switchyard`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-30...build-31)

## Unreleased

- Router RPC: resolve the gateway on each monitoring run and migrate enabled legacy monitoring during installation; prefer STA scan interface, report empty scans, and remove the 50-BSSID result cap.
- Junction: keep established managed uplinks eligible for reconnection during prolonged outages, reset stale probe state, avoid redundant primary route writes, and retry failed nftables updates.
- iOS: allow scanning occupied radios without disconnecting them; expose configured transmit power and removal of a manual cap (hardware and regulatory limits remain active).
- Router and signed iOS device verification pending.

## [build-30] - 2026-11-29

## Verified changes since build-27

- Separate verified local AP associations from cached/upstream neighbors; refresh client list and fix CI compile failure ([`7dc939e7`](https://github.com/soum91/switchyard/commit/7dc939e7e7d8da39ae9a1190120bc6fb9584d370); `.github/workflows/build.yml`, `README.md`, `Switchyard/Router/RouterModel.swift`, and 3 more)
- Add optional DHCP/Wi-Fi fingerprinting and LAN SSDP discovery; verify across all APs ([`63670357`](https://github.com/soum91/switchyard/commit/63670357cf57c14d74845eb54088ee0c252ff0cb); `.github/workflows/build.yml`, `README.md`, `Switchyard/App/DeviceNames.swift`, and 7 more)
- Fix client association classification and verify Kick; refresh IEEE vendor data and infer Bonjour device types ([`55c6dfff`](https://github.com/soum91/switchyard/commit/55c6dfff75071506652ea1b666ea02499c5790c4); `.github/workflows/build.yml`, `README.md`, `Switchyard/App/DeviceNames.swift`, and 5 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-27...build-30)

## [build-27] - 2026-11-14

## Verified changes since build-26

- Devices: guess the maker from the MAC address, flag private Wi-Fi addresses, and add per-device nicknames ([`207f93c4`](https://github.com/soum91/switchyard/commit/207f93c4cf0556da8616e4b7377dbf0500a62e09); `Switchyard/App/DeviceNames.swift`, `Switchyard/Resources/oui.txt`, `Switchyard/Router/RouterModel.swift`, and 2 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-26...build-27)

## [build-26] - 2026-11-11

## Verified changes since build-25

- TP-Link: drive newer firmware through its own page (invisible web view) ([`ea730821`](https://github.com/soum91/switchyard/commit/ea7308213930b16d0aab991e5182d59c2040f43a); `Switchyard/TPLink/TPLinkClient.swift`, `Switchyard/TPLink/TPWebBridge.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-25...build-26)

## [build-25] - 2026-11-11

## Verified changes since build-24

- TP-Link: 'Get the router's web code (no login)' on the setup screen ([`0b2d14a3`](https://github.com/soum91/switchyard/commit/0b2d14a31c7c37d460f2f79f929301a8f49bd9a5); `Switchyard/App/SetupViews.swift`, `Switchyard/TPLink/TPLinkClient.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-24...build-25)

## [build-24] - 2026-11-11

## Verified changes since build-23

- TP-Link: fewer login attempts per connect (avoid the router's lockout) ([`0295a1f9`](https://github.com/soum91/switchyard/commit/0295a1f9faef3303b909c858c0db9bfe749c26ed); `Switchyard/TPLink/TPLinkClient.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-23...build-24)

## [build-23] - 2026-11-11

## Verified changes since build-22

- TP-Link: support the newer signing scheme (SHA-256, RSA-OAEP login, HMAC-SHA256 requests) ([`f06c2ff4`](https://github.com/soum91/switchyard/commit/f06c2ff4f2960449fa138c5b9662ce66771f11e6); `Switchyard/TPLink/TPCrypto.swift`, `Switchyard/TPLink/TPLinkClient.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-22...build-23)

## [build-22] - 2026-11-11

## Verified changes since build-21

- TP-Link: try operation only in the encrypted body, as the TL-WR1502X's page does ([`f30f860b`](https://github.com/soum91/switchyard/commit/f30f860bfdb2c4d29d9a73302f5edb92f1e3e9c5); `Switchyard/TPLink/TPLinkClient.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-21...build-22)

## [build-21] - 2026-11-10

## Verified changes since build-20

- TP-Link: Diagnose from the setup screen when login gives no working session ([`115879e7`](https://github.com/soum91/switchyard/commit/115879e762fcbb0ace46f42b0c7a48cfe2321380); `Switchyard/App/SetupViews.swift`, `Switchyard/TPLink/TPLinkClient.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-20...build-21)

## [build-20] - 2026-11-10

## Verified changes since build-19

- TP-Link: native dashboard for TL-WR1502X in repeater mode ([`7ae293b0`](https://github.com/soum91/switchyard/commit/7ae293b090fcf847b58579a07f3fa925cee0c926); `Switchyard/App/SetupViews.swift`, `Switchyard/App/SwitchyardApp.swift`, `Switchyard/TPLink/TPLinkClient.swift`, and 2 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-19...build-20)

## [build-19] - 2026-11-10

## Verified changes since build-18

- TP-Link: note which pages the router's own interface uses ([`17b6b784`](https://github.com/soum91/switchyard/commit/17b6b784e3c36de377e2d0a798b23f86424f8763); `Switchyard/TPLink/TPCapture.swift`, `Switchyard/TPLink/TPWebView.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-18...build-19)

## [build-18] - 2026-11-10

## Verified changes since build-17

- TP-Link: open the router's own page in Switchyard by default ([`42a972e4`](https://github.com/soum91/switchyard/commit/42a972e48e28138bf389101982ac6d80f9315857); `Switchyard/App/SetupViews.swift`, `Switchyard/App/SwitchyardApp.swift`, `Switchyard/App/Vault.swift`, and 2 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-17...build-18)

## [build-17] - 2026-11-10

## Verified changes since build-16

- TP-Link: show why the dashboard is empty; fix squished loading screen ([`94428b6b`](https://github.com/soum91/switchyard/commit/94428b6b2b0536f3c2f9af00379a2f045ceb2dc1); `Switchyard/TPLink/TPLinkClient.swift`, `Switchyard/TPLink/TPLinkViews.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-16...build-17)

## [build-16] - 2026-11-10

## Verified changes since build-15

- TP-Link: account name field at setup (TL-WR1502X signs in with name + password) ([`f09502d0`](https://github.com/soum91/switchyard/commit/f09502d059c275760543e81d6de4fb9284e0c2e2); `Switchyard/App/SetupViews.swift`, `Switchyard/App/SwitchyardApp.swift`, `Switchyard/App/Vault.swift`, and 2 more)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-15...build-16)

## [build-15] - 2026-11-10

## Verified changes since build-14

- TP-Link diagnosis: trace both login names, follow lazy-loaded UI chunks, include request code ([`fd8fc783`](https://github.com/soum91/switchyard/commit/fd8fc78304eac853fd9048ab9308250048118c03); `Switchyard/TPLink/TPLinkClient.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-14...build-15)

## [build-14] - 2026-11-10

## Verified changes since build-13

- TP-Link: decrypt bare encrypted replies; diagnosis tries request styles ([`f4b6910a`](https://github.com/soum91/switchyard/commit/f4b6910a2683062a3b7f12b4cb6969caee15d5de); `Switchyard/TPLink/TPLinkClient.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-13...build-14)

## [build-13] - 2026-11-10

## Verified changes since build-12

- TP-Link: add Diagnose this router (read-only page discovery with checked Copy, Share, Save) ([`12f3fa08`](https://github.com/soum91/switchyard/commit/12f3fa0896122580e72d50743b392eca195bf43c); `Switchyard/App/DiagnosticReport.swift`, `Switchyard/TPLink/TPLinkClient.swift`, `Switchyard/TPLink/TPLinkViews.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-12...build-13)

## [build-12] - 2026-11-10

## Verified changes since build-11

- TP-Link: log in to travel routers in repeater mode (TL-WR1502X) ([`44274103`](https://github.com/soum91/switchyard/commit/44274103801b5601693984ccfc92588867cefced); `Switchyard/App/SetupViews.swift`, `Switchyard/TPLink/TPLinkClient.swift`)

[Inspect exact code changes](https://github.com/soum91/switchyard/compare/build-11...build-12)

This log records verified, release-specific changes. The [Factual release changelog](.github/workflows/release-changelog.yml) GitHub Action adds entries based on the actual commits between published releases. Entries are not fabricated for older versions that have not been audited.

