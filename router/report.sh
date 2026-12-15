#!/bin/sh
# Wi-Fi and Junction report for troubleshooting. Run it on the router:
#   wget -qO- https://raw.githubusercontent.com/soum91/switchyard/main/router/report.sh | sh
# Then open http://192.168.1.1/switchyard-report.txt in Safari and share the file.
# Passwords and keys are blanked. Takes about 15 seconds.
OUT=/tmp/switchyard-report.txt
exec 3>&1 >"$OUT" 2>&1

sec() { echo; echo "===== $*"; }
mask() { sed -E "s/(\.(key|password|psk|sae_password|private_key|preshared_key)=).*/\1'(hidden)'/"; }

sec "when"
date; uptime
sec "versions"
grep -m1 'VERSION =' /usr/share/rpcd/ucode/switchyard 2>/dev/null
grep -m3 -E 'LINK_FAIL=|invalidates every cached route' /usr/sbin/junction 2>/dev/null | head -3
apk info -v 2>/dev/null | grep -iE 'junction|mt79|mt76|wpad|hostapd|kmod-mt'
cat /etc/openwrt_release 2>/dev/null | grep -E 'DISTRIB_(RELEASE|REVISION|TARGET)'

sec "wireless config (keys hidden)"
uci show wireless | mask
sec "junction config"
uci show junction
sec "upstream network interfaces"
uci show network | grep -E '^network\.(wan|wwan[0-9]*|tailscale)[.=]' | mask

sec "radios: interface combinations"
for p in $(ls /sys/class/ieee80211/ 2>/dev/null); do
	echo "-- $p"; iw phy "$p" info | grep -E 'Antennas' ; iw phy "$p" info | sed -n '/valid interface combinations/,/^[[:space:]]*\*.*Device supports/p' | head -12
done

sec "interfaces: type, channel, width, power"
iw dev | grep -E 'Interface|type|channel|txpower|ssid'

sec "channel airtime (survey, two samples 5 s apart)"
for d in $(iw dev | awk '/Interface/ {print $2}' | grep -- '-ap0'); do
	echo "-- $d (first)"; iw dev "$d" survey dump 2>/dev/null | grep -B1 -A6 'in use'
done
sleep 5
for d in $(iw dev | awk '/Interface/ {print $2}' | grep -- '-ap0'); do
	echo "-- $d (5 s later)"; iw dev "$d" survey dump 2>/dev/null | grep -B1 -A6 'in use'
done

sec "upstream links (router as a client)"
for d in $(iw dev | awk '/Interface/ {print $2}' | grep -- '-sta'); do
	echo "-- $d"; iwinfo "$d" info 2>/dev/null | grep -E 'ESSID|Mode|Signal|Bit Rate'
	iw dev "$d" station dump 2>/dev/null | grep -E 'Station|signal|bitrate|tx packets|tx retries|tx failed|rx packets|rx drop|beacon loss|connected time|inactive'
done

sec "your devices on each Wi-Fi (as the router sees them)"
for d in $(iw dev | awk '/Interface/ {print $2}' | grep -- '-ap'); do
	echo "-- $d"; iw dev "$d" station dump 2>/dev/null | grep -E 'Station|signal|bitrate|tx retries|tx failed|connected time|inactive time'
done

sec "routing"
ip rule
ip -4 route show table all | grep -E '^default|^192\.168\.'
sec "firewall offload"
uci show firewall | grep -i offload

sec "junction status"
cat /tmp/junction.json 2>/dev/null
sec "junction log (last 60)"
tail -60 /tmp/junction.log 2>/dev/null

sec "wifi driver and hostapd messages (last 80)"
logread 2>/dev/null | grep -iE 'hostapd|wpa_supplicant|mt79|mt76|netifd.*wwan|deauth|disassoc' | tail -80
sec "kernel: wifi errors and resets (last 60)"
dmesg 2>/dev/null | grep -iE 'mt79|mt76|wed|mcu|timeout|reset|firmware|hang|error' | tail -60

sec "load and memory"
cat /proc/loadavg; free
top -bn1 2>/dev/null | head -18

exec 1>&3 3>&-
cp "$OUT" /www/switchyard-report.txt 2>/dev/null
echo "Report ready: open http://192.168.1.1/switchyard-report.txt in Safari, then Share > Save to Files, and send it."
echo "($(wc -l < "$OUT") lines; passwords and keys are blanked.)"
