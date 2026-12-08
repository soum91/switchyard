#!/bin/sh
# Installs Junction (several internet sources at once + LuCI page). Run on the router:
#   wget -qO- https://raw.githubusercontent.com/soum91/switchyard/main/packages/luci-app-junction/install.sh | sh
REPO=soum91/switchyard
RAW="https://raw.githubusercontent.com/$REPO/main/packages/luci-app-junction/files"
say() { echo "junction: $*"; }

# Never select a pre-recovery 1.0 APK while a 1.1.1 package is still building.
# JUNCTION_SOURCE_ONLY=1 installs the tested source files directly.
url=
if [ "${JUNCTION_SOURCE_ONLY:-0}" != 1 ]; then
	url=$(wget -qO- "https://api.github.com/repos/$REPO/releases?per_page=40" 2>/dev/null \
		| jsonfilter -e '@[*].assets[*].browser_download_url' 2>/dev/null | grep 'luci-app-junction-1\.1\.1-.*\.apk$' | head -n 1)
fi

if [ -n "$url" ] && command -v apk >/dev/null 2>&1 && wget -qO /tmp/luci-app-junction.apk "$url"; then
	say "installing ${url##*/}"
	if apk add --allow-untrusted /tmp/luci-app-junction.apk; then
		rm -f /tmp/luci-app-junction.apk
		say "done. LuCI: Network > Junction. Shell: junction status"
		exit 0
	fi
	say "the package didn't install, copying the files instead"
fi

# No package: stage every required file before replacing the live installation.
set -e
stage=$(mktemp -d /tmp/junction-install.XXXXXX)
trap 'rm -rf "$stage"' EXIT
for f in junction.sh junction.init junction-recovery.sh junction-recovery.init junction.hotplug junction.js menu.json acl.json junction.defaults junction.config; do
	wget -qO "$stage/$f" "$RAW/$f"
	test -s "$stage/$f"
done
sh -n "$stage/junction.sh"
sh -n "$stage/junction-recovery.sh"
mkdir -p /www/luci-static/resources/view /usr/share/luci/menu.d /usr/share/rpcd/acl.d /etc/hotplug.d/iface /usr/share/junction
[ -f /etc/config/junction ] || cp "$stage/junction.config" /etc/config/junction
for f in junction junction-recovery; do
	cp "$stage/$f.sh" "/usr/sbin/$f"
	cp "$stage/$f.init" "/etc/init.d/$f"
	chmod 755 "/usr/sbin/$f" "/etc/init.d/$f"
done
printf '1.1.1-source\n' > /usr/share/junction/version
cp "$stage/junction.hotplug" /etc/hotplug.d/iface/95-junction
cp "$stage/junction.js" /www/luci-static/resources/view/junction.js
cp "$stage/menu.json" /usr/share/luci/menu.d/luci-app-junction.json
cp "$stage/acl.json" /usr/share/rpcd/acl.d/luci-app-junction.json
sh "$stage/junction.defaults"
rm -f /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null
/etc/init.d/rpcd reload
# File copies alone do not establish that automatic recovery is running.
ready=0
for n in 1 2 3 4 5; do
	status=$(/usr/sbin/junction-recovery status)
	if [ "$(printf '%s' "$status" | jsonfilter -e '@.running')" = true ]; then ready=1; break; fi
	sleep 2
done
[ "$ready" = 1 ] || { say "files installed, but recovery did not start; check logread -e junction-recovery"; exit 1; }
say "files installed; recovery service is running. AP snapshots need 15 seconds of stable health."
printf '%s\n' "$status"
say "LuCI: Network > Junction. Shell: junction-recovery status"
