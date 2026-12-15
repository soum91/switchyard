#!/bin/sh
# Installs Junction (several internet sources at once + LuCI page). Run on the router:
#   wget -qO- https://raw.githubusercontent.com/soum91/switchyard/main/packages/luci-app-junction/install.sh | sh
REPO=soum91/switchyard
cleanup_recovery() {
	# Junction 1.1.x shipped a separate Wi-Fi "recovery" watchdog that paused upstream links and
	# switched Junction off. 1.2 removes it; take out whatever it left behind.
	if [ -x /etc/init.d/junction-recovery ]; then
		/etc/init.d/junction-recovery stop 2>/dev/null
		/etc/init.d/junction-recovery disable 2>/dev/null
	fi
	for p in $(ps w | grep '[j]unction-recovery' | awk '{print $1}'); do kill "$p" 2>/dev/null; done
	rm -f /etc/init.d/junction-recovery /etc/rc.d/*junction-recovery /usr/sbin/junction-recovery
	rm -rf /etc/junction-recovery /var/run/junction-recovery
	for o in recovery_enabled rotation_mode speed_min speed_interval; do uci -q delete "junction.main.$o" || :; done
	uci -q commit junction || :
	return 0
}
RAW="https://raw.githubusercontent.com/$REPO/main/packages/luci-app-junction/files"
say() { echo "junction: $*"; }

# GitHub's API refuses requests without a User-Agent, which OpenWrt's wget doesn't send by default
url=$(wget -U switchyard-installer -qO- "https://api.github.com/repos/$REPO/releases?per_page=40" 2>/dev/null \
	| jsonfilter -e '@[*].assets[*].browser_download_url' 2>/dev/null | grep 'luci-app-junction-1\.[2-9].*\.apk$' | head -n 1)
[ -n "$url" ] || say "couldn't read the release list from GitHub; copying the files instead"

if [ -n "$url" ] && command -v apk >/dev/null 2>&1 && wget -qO /tmp/luci-app-junction.apk "$url"; then
	say "installing ${url##*/}"
	if apk add --allow-untrusted /tmp/luci-app-junction.apk; then
		rm -f /tmp/luci-app-junction.apk
		cleanup_recovery
		/etc/init.d/junction enable 2>/dev/null; /etc/init.d/junction restart 2>/dev/null
		say "done. LuCI: Network > Junction. Shell: junction status"
		exit 0
	fi
	say "the package didn't install, copying the files instead"
fi

# No package (or no apk): put the same files in place by hand. Every step reports its own failure.
get() { wget -qO "$2" "$RAW/$1" || { say "couldn't download $1"; exit 1; }; }
mkdir -p /www/luci-static/resources/view /usr/share/luci/menu.d /usr/share/rpcd/acl.d /etc/hotplug.d/iface
[ -f /etc/config/junction ] || get junction.config /etc/config/junction
get junction.sh /usr/sbin/junction && chmod 755 /usr/sbin/junction
get junction.init /etc/init.d/junction && chmod 755 /etc/init.d/junction
get junction.hotplug /etc/hotplug.d/iface/95-junction
get junction.js /www/luci-static/resources/view/junction.js
get menu.json /usr/share/luci/menu.d/luci-app-junction.json
get acl.json /usr/share/rpcd/acl.d/luci-app-junction.json
get junction.defaults /tmp/junction.defaults
sh /tmp/junction.defaults || say "first-run setup reported a problem (carrying on)"
rm -f /tmp/junction.defaults
cleanup_recovery
rm -f /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null
/etc/init.d/rpcd reload
/etc/init.d/junction enable 2>/dev/null; /etc/init.d/junction restart 2>/dev/null
say "done (files copied). LuCI: Network > Junction. Shell: junction status"
