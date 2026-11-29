# Switchyard

One app for the OpenWrt ASUS (RT-AX1800S, running as an RT-AX57M) and the TP-Link Archer AX1500.

**ASUS (OpenWrt):** live speed and upstream signal, devices (kick off Wi-Fi, cut or restore internet), ad blocking on/off, your own blocked and allowed sites, the WARP tunnel, Wi-Fi names/passwords/channels, guest network, nearby-network scan, router lights and their schedule, drop logging, connection test, logs, package update check, reboot.

**TP-Link:** status, CPU and memory, devices, Wi-Fi bands and guest networks on/off, names and passwords, lights (if the firmware has that page), reboot.

Keystone has the same ASUS controls, through the bridge, so they work away from home.

## One-time router setup (ASUS)

SSH into the router and run:

```
wget -qO- https://raw.githubusercontent.com/soum91/switchyard/main/router/install.sh | sh
```

It installs a small rpcd plugin (`router/switchyard`, ucode) and its permissions file. Then in the app, sign in with the root password once. The router creates a separate `switchyard` login that can only use the plugin; the root password isn't stored.

## Builds

Every push to `main` builds an unsigned IPA (`Switchyard-<version>-build-<n>.ipa`) and publishes a release with a changelog. Sideloading source: `https://raw.githubusercontent.com/soum91/switchyard/source/source.json`

### Device discovery and router plugin v8

Device identification uses the current IEEE MA-L/MA-M/MA-S registries (refreshed during IPA builds), DHCP names and optional OpenWrt umdns cached service/model metadata. Vendor assignments identify a network adapter registrant, not necessarily a retail product. Private MACs cannot be resolved from their prefix. Nicknames override inferred names. Bonjour metadata is available only when the router has a running umdns service and can see the advertisements; no external device lookup is performed. Optional UFP uses DHCP-option and Wi-Fi taxonomy fingerprints; an optional LAN-only SSDP helper adds UPnP service and server hints. No HTTP product-description fetch or external fingerprint submission is performed. Install optional dependencies only if the router has enough storage: `wget -qO- https://raw.githubusercontent.com/soum91/switchyard/main/router/install.sh | sh -s -- --with-discovery`. If a package is unavailable, base discovery remains functional. SSDP results populate on a subsequent refresh; only the LAN interface is queried.

The client list checks hostapd, iwinfo and iw station data and uses bridge forwarding entries only as path evidence. Unknown neighbor types are not labeled wired. Kick checks actual local AP membership and reports verified disconnection separately from an accepted request. Devices behind another AP cannot be disconnected from this router unless that AP is managed separately. Update the router plugin using the existing router/install.sh command to obtain these changes; installing the IPA alone does not upgrade the plugin.

### Router plugin v9: connected versus discovered

The device count is now exclusively current AP-side hostapd association evidence. Empty hostapd results are authoritative; cached driver records cannot override them. When hostapd is unavailable, driver records are explicitly unverified. ARP/neighbor states, bridge forwarding paths and uplink observations are shown separately; they are not evidence of an active Wi-Fi association. DHCP leases are metadata, not online status. The iOS page refreshes periodically, displays last successful refresh and warns about legacy plugin or failed refresh. Updating the router plugin is required. A transparent extender can obscure downstream topology; Switchyard does not claim to enumerate downstream associations without querying the extender itself.

### Router v10 recovery

Fixes an accidental uplink filter in the adblock domain parser that broke dashboard status. The installer validates version, status and clients calls (including application-level errors) before reporting success and restores the previous plugin on failed checks. Optional discovery no longer automatically installs Python. Already installed packages are left untouched.
