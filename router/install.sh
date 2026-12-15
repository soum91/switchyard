#!/bin/sh
# Installs the Switchyard router plugin on OpenWrt. Run it on the router:
#   wget -qO- https://raw.githubusercontent.com/soum91/switchyard/main/router/install.sh | sh
BASE="https://raw.githubusercontent.com/soum91/switchyard/main/router"

say() { echo "switchyard: $*"; }
die() { echo "switchyard: $*" >&2; exit 1; }

pkg_add() {
	if command -v apk >/dev/null 2>&1; then
		apk update >/dev/null 2>&1
		apk add "$@"
	else
		opkg update >/dev/null 2>&1
		opkg install "$@"
	fi
}

# The plugin runs inside rpcd as ucode (LuCI already uses both).
if [ ! -f /usr/lib/rpcd/ucode.so ]; then
	say "adding rpcd-mod-ucode"
	pkg_add rpcd-mod-ucode ucode-mod-fs ucode-mod-uci || die "couldn't install rpcd-mod-ucode"
fi

# The apps talk to the router through uhttpd's /ubus endpoint (LuCI turns it on).
if [ ! -f /usr/lib/uhttpd_ubus.so ]; then
	say "adding uhttpd-mod-ubus"
	pkg_add uhttpd-mod-ubus || die "couldn't install uhttpd-mod-ubus"
fi
if [ -z "$(uci -q get uhttpd.main.ubus_prefix)" ]; then
	uci set uhttpd.main.ubus_prefix='/ubus'
	uci commit uhttpd
	/etc/init.d/uhttpd restart
fi

mkdir -p /usr/share/rpcd/ucode /usr/share/rpcd/acl.d
wget -qO /tmp/switchyard.uc "$BASE/switchyard" || die "download failed (plugin)"
wget -qO /tmp/switchyard.json "$BASE/switchyard.json" || die "download failed (permissions)"
grep -q "switchyard" /tmp/switchyard.uc || die "the plugin download looks wrong"
PLUGIN=/usr/share/rpcd/ucode/switchyard
ACL=/usr/share/rpcd/acl.d/switchyard.json
BACKUP="$(mktemp -d /tmp/switchyard-backup.XXXXXX)" || die "cannot create backup"
[ ! -f "$PLUGIN" ] || cp "$PLUGIN" "$BACKUP/plugin" || die "cannot back up plugin"
[ ! -f "$ACL" ] || cp "$ACL" "$BACKUP/acl" || die "cannot back up permissions"
mv /tmp/switchyard.uc "$PLUGIN" || die "cannot install plugin"
mv /tmp/switchyard.json "$ACL" || die "cannot install permissions"

# Wi-Fi speed test endpoint: the router sends or swallows test data itself, so no internet is involved.
mkdir -p /www/cgi-bin
cat > /www/cgi-bin/switchyard-speed <<'CGI'
#!/bin/sh
# Switchyard Wi-Fi speed test. GET ?mb=N sends N MiB of zeros (max 200); POST discards the body.
if [ "$REQUEST_METHOD" = POST ]; then
	head -c "${CONTENT_LENGTH:-0}" >/dev/null
	printf 'Content-Type: text/plain\r\nCache-Control: no-store\r\n\r\nok\n'
	exit 0
fi
mb=$(echo "$QUERY_STRING" | sed -n 's/.*mb=\([0-9]*\).*/\1/p'); mb=${mb:-50}
[ "$mb" -gt 200 ] && mb=200
printf 'Content-Type: application/octet-stream\r\nCache-Control: no-store\r\n\r\n'
exec head -c $((mb * 1048576)) /dev/zero
CGI
chmod 755 /www/cgi-bin/switchyard-speed

# Install the lightweight background count worker and optional discovery helper.
mkdir -p /usr/libexec
if wget -qO /tmp/switchyard-client-count.uc "$BASE/client-count.uc"; then
	mv /tmp/switchyard-client-count.uc /usr/libexec/switchyard-client-count.uc
	rm -f /tmp/switchyard-count-attempt /tmp/switchyard-client-count.json
else
	say "client count helper unavailable; dashboard count may be unknown"
fi
if wget -qO /tmp/switchyard-ssdp.py "$BASE/ssdp.py"; then
	mv /tmp/switchyard-ssdp.py /usr/libexec/switchyard-ssdp.py
fi
if [ "$1" = "--with-discovery" ]; then
	say "Adding optional discovery packages (availability varies by OpenWrt release)"
	pkg_add umdns || say "umdns unavailable"
	pkg_add ufp || say "ufp unavailable"
	pkg_add ufp-neigh || say "ufp-neigh unavailable"
	if command -v python3 >/dev/null 2>&1; then
		python3 -c 'import socket, fcntl, ipaddress' >/dev/null 2>&1 || say "Python modules unavailable; SSDP may be disabled"
	else
		say "Python not installed; skipping optional SSDP (no automatic Python installation)"
	fi
	for svc in umdns ufp; do
		if [ -x "/etc/init.d/$svc" ]; then
			"/etc/init.d/$svc" enable
			"/etc/init.d/$svc" start
		fi
	done
fi
/etc/init.d/rpcd restart
sleep 2

check_rpc() {
	reply="$(ubus -t 40 call switchyard "$1" 2>/dev/null)" || return 1
	[ -n "$reply" ] || return 1
	if printf '%s' "$reply" | grep -q '"error"[[:space:]]*:'; then
		say "$1 failed: $reply"
		return 1
	fi
	case "$1" in
		version|status) printf '%s' "$reply" | grep -q '"v"[[:space:]]*:' ;;
		clients) printf '%s' "$reply" | grep -q '"c"[[:space:]]*:' ;;
	esac
}
if check_rpc version && check_rpc status && check_rpc clients; then
	# Migrate existing fixed-gateway monitoring only if it was enabled.
	if grep -v '^[[:space:]]*#' /etc/crontabs/root 2>/dev/null | grep -q 'netwatch'; then
		ubus call switchyard netwatch '{"on":true}' >/dev/null || say "netwatch migration failed; toggle monitoring off/on in the app"
	fi
	rm -rf "$BACKUP"
	say "installed; version, status and clients RPC checks passed."
else
	say "RPC checks failed; restoring previous plugin."
	if [ -f "$BACKUP/plugin" ]; then cp "$BACKUP/plugin" "$PLUGIN"; else rm -f "$PLUGIN"; fi
	if [ -f "$BACKUP/acl" ]; then cp "$BACKUP/acl" "$ACL"; else rm -f "$ACL"; fi
	/etc/init.d/rpcd restart
	logread | grep -i -E "rpcd|ucode" | tail -n 15
	die "update rolled back; backup retained at $BACKUP"
fi
