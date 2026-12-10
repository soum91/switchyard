#!/bin/sh
# Gets the router back to a sane state after the Junction 1.1.x "Wi-Fi recovery" builds.
# Run it on the router (Switchyard > Terminal, or SSH):
#   wget -qO- https://raw.githubusercontent.com/soum91/switchyard/main/router/rescue.sh | sh
# It doesn't touch your SSIDs, passwords or saved sources. Wi-Fi blinks once near the end.
BASE="https://raw.githubusercontent.com/soum91/switchyard/main"
say() { echo "rescue: $*"; }

# Run detached so a dropped SSH session (Wi-Fi reload, phone sleeping) can't stop it halfway.
if [ "$1" != --bg ]; then
	wget -qO /tmp/rescue.sh "$BASE/router/rescue.sh" || { say "download failed"; exit 1; }
	rm -f /tmp/rescue.log; : > /tmp/rescue.log
	( trap '' HUP PIPE; sh /tmp/rescue.sh --bg > /tmp/rescue.log 2>&1 < /dev/null ) &
	say "running in the background. If this session drops, reconnect and run:  cat /tmp/rescue.log"
	tail -f /tmp/rescue.log & t=$!
	i=0
	while ! grep -q '^== done' /tmp/rescue.log 2>/dev/null && [ "$i" -lt 900 ]; do sleep 2; i=$((i + 2)); done
	kill "$t" 2>/dev/null
	exit 0
fi

# 1. Stop the watchdog that pauses upstream links and turns Junction off
if [ -x /etc/init.d/junction-recovery ]; then
	/etc/init.d/junction-recovery stop 2>/dev/null
	/etc/init.d/junction-recovery disable 2>/dev/null
fi
for p in $(ps w | grep '[j]unction-recovery' | awk '{print $1}'); do kill "$p" 2>/dev/null; done
uci -q set junction.main.recovery_enabled=0
uci -q set junction.main.rotation_mode=off
uci -q commit junction
say "recovery watchdog stopped"

# 2. Junction 1.2 (the version before the rewrite, without the watchdog) and router plugin v21
wget -qO /tmp/junction-install.sh "$BASE/packages/luci-app-junction/install.sh" && sh /tmp/junction-install.sh
rm -f /tmp/junction-install.sh
wget -qO /tmp/sy-install.sh "$BASE/router/install.sh" && sh /tmp/sy-install.sh
rm -f /tmp/sy-install.sh

# 3. Own Wi-Fi back to full power (drop any lowered txpower)
changed=
for r in $(uci -q show wireless | sed -n "s/^wireless\.\([^.=]*\)=wifi-device$/\1/p"); do
	if [ -n "$(uci -q get "wireless.$r.txpower")" ]; then
		uci -q delete "wireless.$r.txpower"; changed=1
		say "$r: power back to maximum"
	fi
done
if [ -n "$changed" ]; then
	uci commit wireless
	say "reloading Wi-Fi (a few seconds)"
	wifi reload; sleep 12
fi

# 4. Where things stand (no passwords printed)
echo
echo "== radios"
for r in $(uci -q show wireless | sed -n "s/^wireless\.\([^.=]*\)=wifi-device$/\1/p"); do
	echo "$r $(uci -q get "wireless.$r.band") ch=$(uci -q get "wireless.$r.channel") off=$(uci -q get "wireless.$r.disabled" || echo 0)"
done
echo "== networks"
for s in $(uci -q show wireless | sed -n "s/^wireless\.\([^.=]*\)=wifi-iface$/\1/p"); do
	echo "$s $(uci -q get "wireless.$s.device") $(uci -q get "wireless.$s.mode") '$(uci -q get "wireless.$s.ssid")' net=$(uci -q get "wireless.$s.network") off=$(uci -q get "wireless.$s.disabled" || echo 0)"
done
echo "== live"
for d in $(iwinfo 2>/dev/null | awk '/ESSID/ {print $1}'); do
	iwinfo "$d" info 2>/dev/null | awk -v d="$d" '
		/ESSID/ {e=$0; sub(/.*ESSID: /,"",e)} /Mode:/ {m=$2; c=$4} /Tx-Power/ {t=$2} /Signal:/ {g=$2}
		END {print d, m, e, "ch=" c, "tx=" t "dBm", "sig=" g}'
done
echo "== junction"
uci -q show junction | grep -E "main.enabled|\.iface=|\.name=|\.enabled=" | sed 's/^junction\.//'
echo "== internet"
ip -4 route show default
ping -c3 -W2 1.1.1.1 2>&1 | tail -1
free | awk 'NR==2 {printf "memory used %d%%\n", $3*100/$2}'
logread 2>/dev/null | grep -iE 'junction' | tail -5
echo "== done"
