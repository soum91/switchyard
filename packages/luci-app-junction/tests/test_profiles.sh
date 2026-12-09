#!/bin/sh
# Exercise the shipped commands with a real OpenWrt UCI binary and isolated configs.
set -eu
: "${UCI_BIN:?Supply the absolute path to the host-built OpenWrt UCI CLI}"
files=$(cd "$(dirname "$0")/../files" && pwd)
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
export JR_RUN="$t/runtime" JR_DIR="$t/backup" FIXTURE="$t" UCI_BIN
mkdir -p "$t/bin" "$t/config" "$t/override" "$t/delta" "$JR_RUN"
export PATH="$t/bin:$PATH"
cat > "$t/bin/uci" <<'SH'
#!/bin/sh
exec "$UCI_BIN" -c "$FIXTURE/config" -C "$FIXTURE/override" -t "$FIXTURE/delta" "$@"
SH
cat > "$t/bin/action" <<'SH'
#!/bin/sh
echo "${0##*/} $*" >> "$FIXTURE/actions"
SH
chmod +x "$t/bin/uci" "$t/bin/action"
for name in ubus wifi firewall service; do ln -s action "$t/bin/$name"; done
export JUNCTION_LIB="$t/hooks"
cat > "$JUNCTION_LIB" <<'SH'
log() { :; }
jr_log() { :; }
jr_health() { JR_HEALTH_REASON=healthy; return 0; }
SH
sed -e 's|/etc/init.d/junction stop|service stop|g' "$files/junction-recovery.sh" > "$t/recovery"
sed -e 's|^\. /lib/functions.sh|:|' -e "s|^\. /usr/sbin/junction-recovery|. '$t/recovery'|" \
    -e 's|/etc/init.d/junction restart|service restart|g' -e 's|/etc/init.d/firewall reload|firewall reload|g' "$files/junction.sh" > "$t/junction"
junction() { sh "$t/junction" "$@"; }
recovery() { sh "$t/recovery" "$@"; }
expect_absent() { if uci -q get "$1" >/dev/null; then echo "Still present: $1" >&2; exit 1; fi; }
expect_ok() { result=$(junction "$@") || { echo "$result" >&2; exit 1; }; echo "$result" | grep -q '"ok":true'; }
for pkg in junction network wireless firewall; do touch "$t/config/$pkg"; done
uci set junction.main=junction
uci set junction.main.recovery_enabled=1
uci set network.lan=interface
uci set network.wwan=interface
uci set firewall.wan=zone
uci add_list firewall.wan.network=wwan
for radio in radio0 radio1; do
    uci set "wireless.$radio=wifi-device"
    uci set "wireless.ap_$radio=wifi-iface"
    uci set "wireless.ap_$radio.device=$radio"
    uci set "wireless.ap_$radio.mode=ap"
    uci set "wireless.ap_$radio.network=lan"
    uci set "wireless.ap_$radio.ssid=Owner's AP"
    uci set "wireless.ap_$radio.key=fixture-key"
done
profile() {
    iface=$1 radio=$2 ssid=$3 disabled=$4
    uci set "network.$iface=interface"
    uci add_list "firewall.wan.network=$iface"
    uci set "wireless.jc_$iface=wifi-iface"
    uci set "wireless.jc_$iface.device=$radio"
    uci set "wireless.jc_$iface.mode=sta"
    uci set "wireless.jc_$iface.network=$iface"
    uci set "wireless.jc_$iface.ssid=$ssid"
    uci set "wireless.jc_$iface.disabled=$disabled"
    sec=$(uci add junction uplink)
    uci set "junction.$sec.iface=$iface"
    uci set "junction.$sec.name=$ssid"
    uci set "junction.$sec.enabled=0"
    uci set "junction.$sec.managed=1"
}
profile wwan3 radio0 first 0
profile wwan2 radio0 duplicate 1
profile wwan4 radio1 duplicate 0
for pkg in wireless network firewall junction; do uci commit "$pkg"; done
ap=$(uci show wireless.ap_radio0)
other=$(uci show wireless.jc_wwan4)
# Recreate a persisted unsealed transaction with no live recovery heartbeat.
JUNCTION_RECOVERY_LIB=/dev/null
. "$t/recovery"
unset JUNCTION_RECOVERY_LIB
jr_init
jr_snapshot radio0
echo 1 > "$JR_DIR/radio0/pending"
expect_ok remove wwan2
expect_absent wireless.jc_wwan2
expect_absent network.wwan2
! uci show junction | grep -q "iface='wwan2'" || exit 1
[ "$(uci get firewall.wan.network)" = 'wwan wwan3 wwan4' ]
[ ! -f "$t/actions" ] || ! grep -E '^(wifi|ubus|firewall) ' "$t/actions"
# Now remove the active station with the routing toggle still Off.
recovery seal radio0
expect_ok remove wwan3
expect_absent wireless.jc_wwan3
expect_absent network.wwan3
[ "$(uci show wireless.ap_radio0)" = "$ap" ]
[ "$(uci show wireless.jc_wwan4)" = "$other" ]
[ "$(uci get junction.@uplink[0].iface)" = wwan4 ]
[ -f "$JR_DIR/radio0/pending" ]
[ "$(jr_hash radio0)" = "$(cat "$JR_DIR/radio0/expected")" ]
# A saved add during the same observation must survive even a later rollback.
expect_ok add radio0 "New saved" "test-password" saved psk2 '' saved '' ''
[ "$(uci get wireless.jc_wwan2.disabled)" = 1 ]
[ "$(uci get wireless.jc_wwan2.ssid)" = "New saved" ]
recovery restore radio0
expect_absent wireless.jc_wwan3
[ "$(uci get wireless.jc_wwan2.ssid)" = "New saved" ]
[ "$(uci get wireless.ap_radio0.key)" = fixture-key ]
[ "$(uci show wireless.jc_wwan4)" = "$other" ]
# User-owned wireless and network survive removing an imported Junction row.
sec=$(uci add junction uplink)
uci set "junction.$sec.iface=wwan"
uci commit junction
expect_ok remove wwan
[ "$(uci get network.wwan)" = interface ]
# Independent actions on two rows with identical display names are serialized.
expect_ok remove wwan4 & first=$!
expect_ok remove wwan2 & second=$!
wait "$first"; wait "$second"
! uci show junction | grep -q '=uplink$' || exit 1
[ "$(uci get junction.main.sources_initialized)" = 1 ]
# Run the installer defaults again: an intentionally empty list stays empty.
sed '/^\/etc\/init.d\/junction-recovery enable/,$d' "$files/junction.defaults" | sh
! uci show junction | grep -q '=uplink$' || exit 1
[ "$(uci get network.wwan)" = interface ]
sleep 2
[ "$(grep -c '^ubus call network reload' "$t/actions")" = 2 ]
echo 'OpenWrt UCI profile add, remove, contention, rollback and empty-list upgrade passed.'
