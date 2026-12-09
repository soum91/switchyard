#!/bin/sh
# Junction: use several upstream connections at once and drop the ones that go bad.
#
#   junction run                 the daemon (started by /etc/init.d/junction)
#   junction status              JSON for the apps and LuCI
#   junction add RADIO SSID [KEY] [NAME] [ENC]   connect a radio to another source
#   junction remove IFACE        forget a source (and the Wi-Fi link if Junction made it)
#   junction cleanup             take all routing changes back out
#
# How it works: every source keeps its own routing table (100 + n) with a default route through it.
# New connections from the LAN get a connection mark picked by a hash of device + destination, so one
# device talking to one site always uses the same source (logins and streams don't get confused),
# while different devices and sites are spread over the sources by weight. The router's own traffic
# and anything unmarked follows the best source (metric 1 default in the main table).
# A source is dropped when pings through it fail, its loss gets too high, or its signal stays under
# the floor; it comes back after it has been good for a few rounds in a row.

. /lib/functions.sh
JUNCTION_RECOVERY_LIB=/dev/null
. /usr/sbin/junction-recovery
unset JUNCTION_RECOVERY_LIB

RUNDIR=/var/run/junction
STATUS=/tmp/junction.json
LOG=/tmp/junction.log
PIDFILE=/var/run/junction.pid
TBASE=100        # routing table per source: 101, 102, ...
PSRC=900         # ip rule priority for "from <source address>"
PMARK=1000       # ip rule priority for "fwmark <n>"
LANIFS='"br-lan", "br-syguest"'

log() {
	echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"
	logger -t junction "$*"
	n=$(wc -l < "$LOG")
	[ "$n" -gt 300 ] && sed -i "1,$((n - 200))d" "$LOG"
}

# Wireless writes use a private UCI staging directory. A killed writer cannot
# leave global /tmp/.uci deltas that block the independent rollback service.
uci() {
	if [ -n "${JUNCTION_UCI_DIR:-}" ]; then command uci -t "$JUNCTION_UCI_DIR" "$@"
	else command uci "$@"; fi
}
edit_begin() {
	local package
	for package in "$@"; do
		[ -z "$(command uci changes "$package")" ] || {
			echo '{"error":"Apply or revert the unsaved router changes first."}'; return 1;
		}
	done
	umask 077
	JUNCTION_UCI_DIR="$JR_RUN/edit"
	rm -rf "$JUNCTION_UCI_DIR" && mkdir -m 700 "$JUNCTION_UCI_DIR"
}
guard_begin() {
	local r=$1 rc=0
	jr_begin "$r" || rc=$?
	[ "$rc" = 0 ] || [ "$rc" = 3 ] || return 1
	GUARD_RADIO=$r; GUARD_ARMED=$([ "$rc" = 0 ] && echo 1 || echo 0)
}
guard_seal() {
	local r=$GUARD_RADIO armed=$GUARD_ARMED
	guard_abort
	[ "$armed" != 1 ] || jr_seal "$r"
}
guard_abort() {
	local dir=${JUNCTION_UCI_DIR:-}
	unset JUNCTION_UCI_DIR
	[ -z "$dir" ] || rm -rf "$dir"
	GUARD_RADIO=; GUARD_ARMED=0
}

# ---------------------------------------------------------------------------------------------
# config

MAX_PROFILES=32
N=0
add_uplink() {
	local iface name weight en man anchor rotate radio
	[ "$N" -lt "$MAX_PROFILES" ] || return 0
	config_get iface "$1" iface
	[ -n "$iface" ] || return 0
	config_get_bool en "$1" enabled 1
	config_get name "$1" name "$iface"
	config_get weight "$1" weight auto
	config_get_bool man "$1" managed 0
	config_get_bool anchor "$1" anchor 0
	config_get_bool rotate "$1" rotate 0
	radio=$(uci -q get "wireless.jc_$iface.device")
	N=$((N + 1))
	eval "IF_$N=\$iface; NAME_$N=\$name; WCFG_$N=\$weight; EN_$N=\$en; SEC_$N=\$1; MAN_$N=\$man; AN_$N=\$anchor; ROT_$N=\$rotate; RAD_$N=\$radio"
}

load_cfg() {
	N=0
	config_load junction
	config_get_bool ENABLED main enabled 1
	config_get MODE main mode balance
	config_get INTERVAL main interval 5
	config_get MIN_SIGNAL main min_signal -82
	config_get MAX_LOSS main max_loss 30
	config_get ROTATION_MODE main rotation_mode off
	config_get SPEED_MIN main speed_min 10
	config_get SPEED_INTERVAL main speed_interval 300
	config_get TARGETS main target '1.1.1.1 8.8.8.8 9.9.9.9'
	config_foreach add_uplink uplink
}

# ---------------------------------------------------------------------------------------------
# what each source looks like right now: sets UP DEV IP GW SIG RATE SSID

facts() {
	local j
	UP=0; DEV=; IP=; GW=; SIG=; RATE=; SSID=; RTT=
	j=$(ifstatus "$1" 2>/dev/null) || return 0
	[ "$(echo "$j" | jsonfilter -e '@.up')" = true ] && UP=1
	DEV=$(echo "$j" | jsonfilter -e '@.l3_device')
	IP=$(echo "$j" | jsonfilter -e '@["ipv4-address"][0].address')
	GW=$(echo "$j" | jsonfilter -e '@.route[@.target="0.0.0.0"].nexthop' | head -n 1)
	[ -n "$GW" ] || GW=$(echo "$j" | jsonfilter -e '@.inactive.route[@.target="0.0.0.0"].nexthop' | head -n 1)
	if [ -n "$DEV" ] && w=$(iwinfo "$DEV" info 2>/dev/null) && [ -n "$w" ]; then
		SIG=$(echo "$w" | sed -n 's/.*Signal: \(-\{0,1\}[0-9]*\) dBm.*/\1/p' | head -n 1)
		RATE=$(echo "$w" | sed -n 's/.*Bit Rate: \([0-9]*\).*/\1/p' | head -n 1)
		SSID=$(echo "$w" | sed -n 's/.*ESSID: "\(.*\)".*/\1/p' | head -n 1)
	fi
}

# ---------------------------------------------------------------------------------------------
# probing

ROUND=0
probe() {   # $1 = source address; sets OK (1/0) and RTT
	local count t out
	count=$(echo $TARGETS | wc -w)
	t=$(echo $TARGETS | cut -d' ' -f$(( (ROUND % count) + 1 )))
	out=$(ping -c 1 -W 1 -I "$1" "$t" 2>/dev/null)
	if echo "$out" | grep -q 'time='; then
		OK=1
		RTT=$(echo "$out" | sed -n 's/.*time=\([0-9.]*\).*/\1/p' | head -n 1)
	else
		# one more target before calling it a failure, so one dead DNS server isn't a dead link
		t=$(echo $TARGETS | cut -d' ' -f$(( ((ROUND + 1) % count) + 1 )))
		out=$(ping -c 1 -W 1 -I "$1" "$t" 2>/dev/null)
		if echo "$out" | grep -q 'time='; then
			OK=1
			RTT=$(echo "$out" | sed -n 's/.*time=\([0-9.]*\).*/\1/p' | head -n 1)
		else
			OK=0; RTT=
		fi
	fi
}

loss_of() {   # history string of 1/0 -> percent lost
	local h=$1 len zeros
	len=${#h}
	[ "$len" -gt 0 ] || { echo 0; return; }
	zeros=$(echo "$h" | tr -cd 0 | wc -c)
	echo $(( zeros * 100 / len ))
}

# ---------------------------------------------------------------------------------------------
# one round: look at every source and decide which are usable

check() {
	local i iface en h ok fails oks low st loss reason w man ds seen now anchor rotate
	ROUND=$((ROUND + 1))
	i=1
	while [ "$i" -le "$N" ]; do
		eval "iface=\$IF_$i; en=\$EN_$i; h=\$H_$i; fails=\${F_$i:-0}; oks=\${O_$i:-0}; low=\${L_$i:-0}; st=\${ST_$i:-?}"
		eval "anchor=\$AN_$i; rotate=\$ROT_$i"
		facts "$iface"
		reason=
		if [ "$en" != 1 ]; then
			st=0; reason=off
			[ "$rotate" = 1 ] && [ "$anchor" != 1 ] && reason="rotation standby"
		elif [ "$UP" != 1 ] || [ -z "$IP" ] || [ -z "$GW" ]; then
			st=0; reason=down; h=; oks=0; fails=0; low=0
			# Health checks must never mutate wireless configuration. A source
			# stays enabled and netifd/wpa_supplicant can reconnect it.
			eval "ds=\$DS_$i"
			now=$(date +%s)
			[ -n "$ds" ] || { ds=$now; eval "DS_$i=\$now"; }
			reason="waiting for connection ($((now - ds)) s)"
		else
			eval "DS_$i=; SEEN_$i=1"
			ensure_table "$i"
			probe "$IP"
			h=$(echo "$h$OK" | sed 's/.*\(..........\)$/\1/')
			if [ "$OK" = 1 ]; then oks=$((oks + 1)); fails=0; else fails=$((fails + 1)); oks=0; fi
			if [ "$anchor" != 1 ] && [ -n "$SIG" ] && [ "$SIG" -lt "$MIN_SIGNAL" ]; then low=$((low + 1)); else low=0; fi
			loss=$(loss_of "$h")
			if [ "$st" = 1 ]; then
				if [ "$fails" -ge 3 ]; then st=0; reason="no internet"
				elif [ "$low" -ge 3 ]; then st=0; reason="weak signal ($SIG dBm)"
				elif [ "${#h}" -ge 5 ] && [ "$loss" -gt "$MAX_LOSS" ]; then st=0; reason="losing $loss% of packets"
				fi
			elif [ "$st" = "?" ]; then
				# first look after start: trust one good ping so a reboot doesn't wait 15 s
				if [ "$OK" = 1 ] && [ "$low" = 0 ]; then st=1; else st=0; reason="no internet"; fi
			else
				if [ "$oks" -ge 3 ] && [ "$low" = 0 ]; then
					st=1; h=111
				elif [ "$low" -gt 0 ]; then reason="weak signal ($SIG dBm)"
				else reason="no internet"
				fi
			fi
		fi
		eval "prev=\${ST_$i:-?}"
		if [ "$prev" != "$st" ] && [ "$prev" != "?" ]; then
			eval "nm=\$NAME_$i"
			if [ "$st" = 1 ]; then log "$nm is back"; else log "$nm dropped: ${reason:-down}"; fi
		fi
		[ "$st" = 1 ] || eval "R_$i=\$reason"
		[ "$st" = 1 ] && eval "R_$i="
		eval "EN_$i=\$en; H_$i=\$h; F_$i=\$fails; O_$i=\$oks; L_$i=\$low; ST_$i=\$st"
		eval "UP_$i=\$UP; DEV_$i=\$DEV; IP_$i=\$IP; GW_$i=\$GW; SIG_$i=\$SIG; RATE_$i=\$RATE; SSID_$i=\$SSID; RTT_$i=\$RTT"
		# weight: fixed, or "auto" = link rate (wired counts as 300) scaled down by loss
		eval "w=\$WCFG_$i"
		if [ "$w" = auto ] || [ -z "$w" ]; then
			# signal says more about what a link can carry than the bit rate, which drops when idle
			if [ -n "$SIG" ]; then
				w=$((SIG + 100))
				[ "$w" -gt 60 ] && w=60
				[ "$w" -lt 5 ] && w=5
			else
				w=60
			fi
			loss=$(loss_of "$h")
			w=$(( w * (100 - loss) / 100 ))
		fi
		[ "$w" -ge 1 ] 2>/dev/null || w=1
		eval "W_$i=\$w"
		i=$((i + 1))
	done
}

# Each source's own table, so pings from its address (and its marked connections) always leave
# through it, even while it isn't in use.
ensure_table() {
	local i=$1 t ipv dev gw
	t=$((TBASE + i))
	eval "dev=\$DEV; gw=\$GW; ipv=\$IP"
	ip route replace default via "$gw" dev "$dev" onlink table "$t" 2>/dev/null
	eval "old=\$RULEIP_$i"
	if [ "$old" != "$ipv" ]; then
		while ip rule del pref $((PSRC + i)) 2>/dev/null; do :; done
		ip rule add from "$ipv" table "$t" pref $((PSRC + i))
		eval "RULEIP_$i=\$ipv"
	fi
	ip rule show 2>/dev/null | grep -q "^$((PMARK + i)):" || ip rule add fwmark "$i" table "$t" pref $((PMARK + i))
	[ -w "/proc/sys/net/ipv4/conf/$dev/rp_filter" ] && echo 2 > "/proc/sys/net/ipv4/conf/$dev/rp_filter"
}

# ---------------------------------------------------------------------------------------------
# apply the decision

APPLIED=
apply() {
	local i st w total sig best bestw healthy map lo hi share dev gw anchor bestanchor
	total=0; healthy=0; best=0; bestw=0; bestanchor=-1
	i=1
	while [ "$i" -le "$N" ]; do
		eval "st=\$ST_$i; w=\$W_$i; anchor=\$AN_$i"
		if [ "$st" = 1 ]; then
			healthy=$((healthy + 1))
			total=$((total + w))
			if [ "$anchor" -gt "$bestanchor" ] ||
			   { [ "$anchor" = 0 ] && [ "$bestanchor" = 0 ] && [ "$MODE" != failover ] && [ "$w" -gt "$bestw" ]; }; then
				best=$i; bestw=$w; bestanchor=$anchor
			fi
		else
			eval "dev=\$DEV_$i"
			[ -n "$dev" ] || ip route flush table $((TBASE + i)) 2>/dev/null
		fi
		i=$((i + 1))
	done

	# Reserve one bucket per healthy source, then proportionally allocate the rest.
	map=; lo=0; sig="$MODE"
	if [ "$MODE" = balance ] && [ "$healthy" -ge 2 ]; then
		i=1
		while [ "$i" -le "$N" ]; do
			eval "st=\$ST_$i; w=\$W_$i"
			share=0
			if [ "$st" = 1 ]; then
				share=$((1 + w * (100 - healthy) / total))
			fi
			eval "SHARE_$i=\$share"
			i=$((i + 1))
		done
		# make the shares add up to 100 by giving the remainder to the best source
		sum=0; i=1
		while [ "$i" -le "$N" ]; do eval "sum=\$((sum + SHARE_$i))"; i=$((i + 1)); done
		eval "SHARE_$best=\$((SHARE_$best + 100 - sum))"
		i=1
		while [ "$i" -le "$N" ]; do
			eval "share=\$SHARE_$i"
			if [ "$share" -gt 0 ]; then
				hi=$((lo + share - 1))
				map="$map${map:+, }$lo-$hi : $i"
				lo=$((hi + 1))
			fi
			i=$((i + 1))
		done
		sig="$sig|$map"
	else
		i=1
		while [ "$i" -le "$N" ]; do
			share=0; [ "$i" = "$best" ] && share=100
			eval "SHARE_$i=\$share"
			i=$((i + 1))
		done
	fi
	ACTIVE=$best
	if [ "$best" != 0 ]; then eval "sig=\"\$sig|\$best|\$GW_$best|\$DEV_$best\""; fi

	# Re-asserted every round: the kernel drops these when a link bounces, and netifd won't put them back.
	if [ "$best" != 0 ]; then
		eval "gw=\$GW_$best; dev=\$DEV_$best"
		# Avoid gratuitous route updates while the selected route is unchanged.
		ip -4 route show default dev "$dev" | grep -F "default via $gw dev $dev " | grep -q 'metric 1\( \|$\)' ||
			ip route replace default via "$gw" dev "$dev" onlink metric 1
	elif [ -n "$APPLIED" ]; then
		ip route del default metric 1 2>/dev/null
	fi
	if [ -n "$map" ]; then
		nft list table inet junction >/dev/null 2>&1 || APPLIED=
	fi

	[ "$sig" = "$APPLIED" ] && return 0

	if [ -n "$map" ]; then
		nft -f - <<EOF
table inet junction
delete table inet junction
table inet junction {
	chain pre {
		type filter hook prerouting priority mangle; policy accept;
		iifname != { $LANIFS } return
		meta nfproto != ipv4 return
		ip daddr { 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16, 224.0.0.0/3 } return
		ct state new ct mark set jhash ip saddr . ip daddr mod 100 seed 0x4a43 map { $map }
		ct mark != 0 meta mark set ct mark
	}
}
EOF
		[ "$?" = 0 ] || { log "failed to update routing marks; retrying"; return 1; }
	else
		nft delete table inet junction 2>/dev/null
	fi
	APPLIED=$sig
}

# ---------------------------------------------------------------------------------------------
# status

jstr() { printf '"%s"' "$(echo "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }
jnum() { [ -n "$1" ] && echo "$1" || echo null; }

write_status() {
	local i out first iface st
	out="{\"enabled\":$ENABLED,\"mode\":$(jstr "$MODE"),\"active\":"
	if [ "${ACTIVE:-0}" != 0 ]; then eval "out=\"\$out\$(jstr \"\$IF_$ACTIVE\")\""; else out="${out}null"; fi
	out="$out,\"min_signal\":$MIN_SIGNAL,\"max_loss\":$MAX_LOSS,\"interval\":$INTERVAL,\"time\":$(date +%s),\"uplinks\":["
	first=1; i=1
	while [ "$i" -le "$N" ]; do
		[ "$first" = 1 ] || out="$out,"
		first=0
		eval "iface=\$IF_$i; st=\$ST_$i"
		eval "out=\"\$out{\\\"iface\\\":\$(jstr \"\$IF_$i\"),\\\"name\\\":\$(jstr \"\$NAME_$i\"),\\\"enabled\\\":\$EN_$i\""
		eval "out=\"\$out,\\\"up\\\":\${UP_$i:-0},\\\"healthy\\\":\$( [ \"\$ST_$i\" = 1 ] && echo true || echo false)\""
		eval "out=\"\$out,\\\"dev\\\":\$(jstr \"\$DEV_$i\"),\\\"ip\\\":\$(jstr \"\$IP_$i\"),\\\"gw\\\":\$(jstr \"\$GW_$i\"),\\\"ssid\\\":\$(jstr \"\$SSID_$i\")\""
		eval "out=\"\$out,\\\"signal\\\":\$(jnum \"\$SIG_$i\"),\\\"rate\\\":\$(jnum \"\$RATE_$i\"),\\\"rtt\\\":\$(jnum \"\$RTT_$i\"),\\\"loss\\\":\$(loss_of \"\$H_$i\")\""
		eval "out=\"\$out,\\\"weight\\\":\$(jstr \"\$WCFG_$i\"),\\\"share\\\":\${SHARE_$i:-0},\\\"reason\\\":\$(jstr \"\$R_$i\")}\""
		i=$((i + 1))
	done
	echo "$out],\"log\":$(wc -l < "$LOG" 2>/dev/null || echo 0)}" > "$STATUS.tmp"
	mv "$STATUS.tmp" "$STATUS"
}

# ---------------------------------------------------------------------------------------------

cleanup() {
	local i
	nft delete table inet junction 2>/dev/null
	ip route del default metric 1 2>/dev/null
	i=1
	while [ "$i" -le "$MAX_PROFILES" ]; do
		while ip rule del pref $((PSRC + i)) 2>/dev/null; do :; done
		while ip rule del pref $((PMARK + i)) 2>/dev/null; do :; done
		ip route flush table $((TBASE + i)) 2>/dev/null
		i=$((i + 1))
	done
	rm -f "$STATUS" "$PIDFILE"
}

# OpenWrt gives an upstream with no metric the top-priority default route (metric 0), which would
# beat Junction's own (metric 1) and carry everything. Give every upstream a metric once.
ensure_metrics() {
	local i m n=1 changed=
	for i in $(uci -q show network | sed -n 's/^network\.\([^.=]*\)=interface$/\1/p'); do
		case "$i" in wan|wwan|wwan[0-9]*) ;; *) continue ;; esac
		m=$(uci -q get "network.$i.metric")
		if [ -z "$m" ] || [ "$m" = 0 ]; then
			while uci -q show network | grep -q "\.metric='$((10 * n))'"; do n=$((n + 1)); done
			uci set "network.$i.metric=$((10 * n))"
			changed=1
			n=$((n + 1))
		fi
	done
	if [ -n "$changed" ]; then
		uci commit network
		log "gave the upstream interfaces route metrics so Junction's choice takes effect"
		/etc/init.d/network reload
		sleep 5
	fi
}

run() {
	load_cfg
	[ "$ENABLED" = 1 ] || { cleanup; exit 0; }
	ensure_metrics
	echo $$ > "$PIDFILE"
	trap 'cleanup; exit 0' TERM INT
	trap 'kill $SLEEPER 2>/dev/null' USR1
	log "started ($MODE, $N sources)"
	NEXT_ROTATION=$(($(date +%s) + ROTATE_SCAN))
	while :; do
		check
		apply
		write_status
		rotate_sources
		# a source that just failed gets rechecked every second until it's decided either way
		wait_for=$INTERVAL
		i=1
		while [ "$i" -le "$N" ]; do
			eval "f=\${F_$i:-0}; o=\${O_$i:-0}; st=\${ST_$i}"
			{ [ "$st" = 1 ] && [ "$f" -gt 0 ]; } || { [ "$st" = 0 ] && [ "$o" -gt 0 ]; } && wait_for=1
			i=$((i + 1))
		done
		sleep "$wait_for" &
		SLEEPER=$!
		wait $SLEEPER 2>/dev/null
	done
}

# ---------------------------------------------------------------------------------------------
# Automatic rotation: opt-in managed profiles only. Never reload a radio
# with an anchor, an unmanaged station or multiple active stations.
# A healthy station is only replaced after two scans favor the same candidate.
ROTATE_SCAN=60
ROTATE_COOLDOWN=180
ROTATE_RETRY=300
ROTATE_MARGIN=12
ROTATE_FAIL=30

# A successful bounded download measures available internet throughput, not PHY
# rate or traffic demand. Return no sample on HTTP, TLS or routing errors.
speed_sample() {
	local i=$1 ip dev other j output rc
	command -v curl >/dev/null 2>&1 || return 1
	eval "ip=\$IP_$i; dev=\$DEV_$i"
	[ -n "$ip" ] && [ -n "$dev" ] || return 1
	j=1
	while [ "$j" -le "$N" ]; do
		if [ "$j" != "$i" ]; then
			eval "other=\$IP_$j"
			[ "$other" != "$ip" ] || return 1
		fi
		j=$((j+1))
	done
	ip -4 route show table $((TBASE+i)) | grep -F "dev $dev " | grep -q '^default ' || return 1
	output=$(curl -q -4 --noproxy '*' --interface "$ip" --connect-timeout 4 --max-time 12 --max-filesize 2000000 -s -o /dev/null -w '%{http_code} %{size_download} %{speed_download}' 'https://speed.cloudflare.com/__down?bytes=2000000' 2>/dev/null)
	rc=$?
	speed_parse "$rc" "$output"
}

speed_parse() {
	printf '%s\n' "$2" | awk -v rc="$1" '
		$1==200 && $2>=65536 && $2<=2000000 && $3>0 && (rc==28 || (rc==0 && $2==2000000)) {printf "%.3f\n", $3*8/1000000; ok=1}
		END {exit !ok}'
}

speed_below() {
	awk -v s="$1" -v limit="$2" 'BEGIN {exit !(s!="" && s+0<limit+0)}'
}

speed_improved() {
	awk -v s="$1" -v old="$2" 'BEGIN {exit !(s!="" && old!="" && s+0>=old+0)}'
}

rotation_radio_ok() {
	local radio=$1 active=$2 s net sec
	[ "$(uci -q get "wireless.$radio")" = wifi-device ] || return 1
	[ "$(uci -q get "wireless.$radio.disabled")" != 1 ] || return 1
	# Check fresh configuration, not only cached daemon state.
	for sec in $(uci -q show junction | sed -n 's/^junction\.\([^.=]*\)=uplink$/\1/p'); do
		[ "$(uci -q get "junction.$sec.anchor")" = 1 ] || continue
		net=$(uci -q get "junction.$sec.iface")
		for s in $(uci -q show wireless | sed -n 's/^wireless\.\([^.=]*\)=wifi-iface$/\1/p'); do
			[ "$(uci -q get "wireless.$s.device")" = "$radio" ] || continue
			[ "$(uci -q get "wireless.$s.mode")" = sta ] || continue
			case " $(uci -q get "wireless.$s.network") " in *" $net "*) return 1 ;; esac
		done
	done
	for s in $(uci -q show wireless | sed -n 's/^wireless\.\([^.=]*\)=wifi-iface$/\1/p'); do
		[ "$(uci -q get "wireless.$s.device")" = "$radio" ] || continue
		[ "$(uci -q get "wireless.$s.mode")" = sta ] || continue
		[ "$(uci -q get "wireless.$s.disabled")" != 1 ] || continue
		[ -n "$active" ] && [ "$s" = "jc_$active" ] || return 1
	done
	return 0
}

rotation_signal() {
	# Exact SSID match, or exact BSSID if a profile is pinned.
	printf '%s\n' "$1" | awk -v ssid="$2" -v pin="$3" '
		function flush() {
			if (name==ssid && (pin=="" || tolower(mac)==tolower(pin)) && sig ~ /^-[0-9]+$/ && (best=="" || sig+0>best+0)) best=sig
		}
		/Address:/ { flush(); name=""; sig=""; mac=$0; sub(/^.*Address: */,"",mac); sub(/[[:space:]].*$/,"",mac) }
		/ESSID: "/ { name=$0; sub(/^.*ESSID: "/,"",name); sub(/"[^"]*$/,"",name) }
		/Signal: -[0-9]+ dBm/ { sig=$0; sub(/^.*Signal: /,"",sig); sub(/ .*/,"",sig) }
		END { flush(); if(best!="") print best }
	'
}

rotation_better() {
	# Missing/failed active link: a visible candidate can be tried.
	# Healthy link: require a real, sustained RSSI advantage.
	local healthy=$1 current=$2 candidate=$3
	[ -n "$candidate" ] && [ "$candidate" -ge "$MIN_SIGNAL" ] || return 1
	[ "$healthy" != 1 ] && return 0
	[ -n "$current" ] && [ "$candidate" -ge $((current + ROTATE_MARGIN)) ]
}

rotation_activate() {
	local radio=$1 old=$2 new=$3 now=$4 of nf os ns
	case "$(uci -q get junction.main.rotation_mode)" in failure|speed|auto) ;; *) return 1 ;; esac
	eval "nf=\$IF_$new; ns=\$SEC_$new"
	[ "$old" = 0 ] || eval "of=\$IF_$old; os=\$SEC_$old"
	rotation_radio_ok "$radio" "$of" || return 1
	[ "$(uci -q get "junction.$ns.rotate")" = 1 ] || return 1
	[ "$(uci -q get "junction.$ns.anchor")" != 1 ] || return 1
	[ "$(uci -q get "junction.$ns.managed")" = 1 ] || return 1
	[ "$(uci -q get "wireless.jc_$nf.device")" = "$radio" ] || return 1
	[ "$(uci -q get "wireless.jc_$nf.disabled")" = 1 ] || return 1
	[ -z "$(uci changes wireless)" ] && [ -z "$(uci changes junction)" ] || return 1
	if [ "$old" != 0 ]; then
		[ "$(uci -q get "junction.$os.rotate")" = 1 ] && [ "$(uci -q get "junction.$os.anchor")" != 1 ] || return 1
	fi
	edit_begin wireless junction && guard_begin "$radio" || { guard_abort; return 1; }
	if [ "$old" != 0 ]; then
		uci set "wireless.jc_$of.disabled=1" && uci set "junction.$os.enabled=0" || { guard_abort; return 1; }
	fi
	uci set "wireless.jc_$nf.disabled=0" && uci set "junction.$ns.enabled=1" || { guard_abort; return 1; }
	uci commit wireless && uci commit junction || { log "rotation commit failed; recovery pending"; guard_abort; return 1; }
	guard_seal || return 1
	if [ "$old" != 0 ]; then
		eval "EN_$old=0; ST_$old=0; H_$old=; RETRY_$old=$((now + ROTATE_RETRY)); R_$old='rotation standby'"
	fi
	eval "EN_$new=1; ST_$new='?'; H_$new=; O_$new=0; F_$new=0; L_$new=0; BAD_$new=0; RETRY_$new=$((now + ROTATE_RETRY))"
	log "rotation on $radio: ${of:-idle} -> $nf"
	# Saved interfaces already have a persistent network and WAN zone.
	# netifd applies changed interfaces in one reload.
	ubus call network reload >/dev/null 2>&1
	/etc/init.d/firewall reload >/dev/null 2>&1
	return 0
}

rotate_sources() {
	local now radio radios= i r rot an man en iface healthy current bad old oldif nactive dev scan s pin sig best bestsig retry last chosen votes
	local policy minimum period lastsample sample lows trialold trialbase trialat standby
	policy=$(uci -q get junction.main.rotation_mode || true)
	[ -n "$policy" ] || policy=${ROTATION_MODE:-off}
	case "$policy" in failure|speed|auto) ;; *) return 0 ;; esac
	minimum=$(uci -q get junction.main.speed_min || true)
	case "$minimum" in ''|*[!0-9]*) minimum=${SPEED_MIN:-10} ;; esac
	[ "$minimum" -ge 1 ] && [ "$minimum" -le 500 ] || minimum=10
	period=$(uci -q get junction.main.speed_interval || true)
	case "$period" in ''|*[!0-9]*) period=${SPEED_INTERVAL:-300} ;; esac
	[ "$period" -ge 60 ] && [ "$period" -le 3600 ] || period=300
	now=$(date +%s)
	[ "$now" -ge "${NEXT_ROTATION:-0}" ] || return 0
	NEXT_ROTATION=$((now + ROTATE_SCAN))
	# Persist per-radio cooldown in daemon memory; a fresh daemon waits a scan interval.
	i=1
	while [ "$i" -le "$N" ]; do
		eval "r=\$RAD_$i; rot=\$ROT_$i; an=\$AN_$i; man=\$MAN_$i"
		if [ "$rot" = 1 ] && [ "$an" != 1 ] && [ "$man" = 1 ] && [ -n "$r" ]; then
			case "$r" in *[!A-Za-z0-9_]*) ;; *) case " $radios " in *" $r "*) ;; *) radios="$radios $r" ;; esac ;; esac
		fi
		i=$((i + 1))
	done
	for radio in $radios; do
		eval "last=\${LAST_$radio:-0}"
		old=0; oldif=; nactive=0; healthy=0; current=; bad=0
		i=1
		while [ "$i" -le "$N" ]; do
			eval "r=\$RAD_$i; en=\$EN_$i; rot=\$ROT_$i; an=\$AN_$i; iface=\$IF_$i"
			if [ "$r" = "$radio" ] && [ "$en" = 1 ]; then
				nactive=$((nactive + 1))
				if [ "$rot" = 1 ] && [ "$an" != 1 ]; then
					old=$i; oldif=$iface
					eval "healthy=\$ST_$i; current=\$SIG_$i; bad=\${BAD_$i:-0}"
					if [ "$healthy" = 1 ]; then bad=0; elif [ "$bad" = 0 ]; then bad=$now; fi
					eval "BAD_$i=$bad"
				fi
			fi
			i=$((i + 1))
		done
		[ "$nactive" -le 1 ] && { [ "$nactive" = 0 ] || [ "$old" != 0 ]; } || continue
		rotation_radio_ok "$radio" "$oldif" || continue
		eval "trialold=\${TRIALOLD_$radio:-0}; trialbase=\${TRIALBASE_$radio:-}; trialat=\${TRIALAT_$radio:-0}"
		# A speed-triggered switch is a trial; verify on the new path after
		# association. Restore the prior profile if slower or unavailable.
		if [ "$trialold" != 0 ]; then
			if [ "$policy" != speed ] || [ "$old" = 0 ]; then
				eval "TRIALOLD_$radio=0"
			elif [ $((now-trialat)) -ge 30 ]; then
				sample=
				[ "$healthy" != 1 ] || sample=$(speed_sample "$old")
				if speed_improved "$sample" "$trialbase"; then
					log "rotation on $radio verified: $trialbase -> $sample Mbps"
					eval "TRIALOLD_$radio=0; SPEEDLOW_$old=0; SPEEDAT_$old=$now"
				elif [ -n "$sample" ] || [ $((now-trialat)) -ge 120 ]; then
					if jr_locked rotation_activate "$radio" "$old" "$trialold" "$now"; then
						log "rotation on $radio reverted: replacement slower or unverified"
						eval "TRIALOLD_$radio=0; LAST_$radio=$now; SPEEDLOW_$trialold=0; SPEEDAT_$trialold=$now"
					fi
				fi
			fi
			continue
		fi
		[ $((now - last)) -ge "$ROTATE_COOLDOWN" ] || continue
		# Avoid paying for a throughput probe if no eligible standby profile exists.
		standby=0; i=1
		while [ "$i" -le "$N" ]; do
			eval "r=\$RAD_$i; en=\$EN_$i; rot=\$ROT_$i; an=\$AN_$i; man=\$MAN_$i; retry=\${RETRY_$i:-0}"
			if [ "$r" = "$radio" ] && [ "$en" = 0 ] && [ "$rot" = 1 ] && [ "$an" != 1 ] && [ "$man" = 1 ] && [ "$now" -ge "$retry" ]; then
				standby=1; break
			fi
			i=$((i+1))
		done
		[ "$standby" = 1 ] || continue
		sample=
		if [ "$old" != 0 ] && [ "$healthy" = 1 ]; then
			case "$policy" in
				failure) continue ;;
				speed)
					eval "lastsample=\${SPEEDAT_$old:-0}; lows=\${SPEEDLOW_$old:-0}"
					[ $((now-lastsample)) -ge "$period" ] || continue
					eval "SPEEDAT_$old=$now"
					sample=$(speed_sample "$old")
					if [ -z "$sample" ]; then
						eval "SPEEDLOW_$old=0"
						log "speed probe unavailable on $oldif; no speed-based rotation"
						continue
					fi
					log "speed probe $oldif: $sample Mbps"
					if speed_below "$sample" "$minimum"; then lows=$((lows+1)); else lows=0; fi
					eval "SPEEDLOW_$old=$lows"
					[ "$lows" -ge 2 ] || continue
					;;
			esac
		fi
		if [ "$old" != 0 ] && [ "$healthy" != 1 ] && [ $((now - bad)) -lt "$ROTATE_FAIL" ]; then continue; fi
		dev=
		if [ "$old" != 0 ]; then eval "dev=\$DEV_$old"; fi
		[ -n "$dev" ] || dev=$(ubus call network.wireless status 2>/dev/null | jsonfilter -e "@.$radio.interfaces[*].ifname" | head -n 1)
		[ -n "$dev" ] || continue
		scan=$(timeout 15 iwinfo "$dev" scan 2>/dev/null)
		[ -n "$scan" ] || continue
		best=0; bestsig=-200
		i=1
		while [ "$i" -le "$N" ]; do
			eval "r=\$RAD_$i; en=\$EN_$i; rot=\$ROT_$i; an=\$AN_$i; man=\$MAN_$i; iface=\$IF_$i; retry=\${RETRY_$i:-0}"
			if [ "$r" = "$radio" ] && [ "$en" = 0 ] && [ "$rot" = 1 ] && [ "$an" != 1 ] && [ "$man" = 1 ] && [ "$now" -ge "$retry" ]; then
				s=$(uci -q get "wireless.jc_$iface.ssid")
				pin=$(uci -q get "wireless.jc_$iface.bssid")
				sig=$(rotation_signal "$scan" "$s" "$pin")
				if [ "$policy" = speed ] && [ -n "$sample" ]; then
					# RSSI is only an eligibility floor for a throughput trial.
					rotation_better 0 '' "$sig" && [ "$sig" -gt "$bestsig" ] && { best=$i; bestsig=$sig; }
				elif rotation_better "$healthy" "$current" "$sig" && [ "$sig" -gt "$bestsig" ]; then best=$i; bestsig=$sig; fi
			fi
			i=$((i + 1))
		done
		eval "chosen=\${CAND_$radio:-0}; votes=\${VOTES_$radio:-0}"
		if [ "$best" = 0 ]; then eval "CAND_$radio=0; VOTES_$radio=0"; continue; fi
		if [ "$chosen" = "$best" ]; then votes=$((votes + 1)); else votes=1; fi
		eval "CAND_$radio=$best; VOTES_$radio=$votes"
		[ "$healthy" != 1 ] || [ "$policy" = speed ] || [ "$votes" -ge 2 ] || continue
		if jr_locked rotation_activate "$radio" "$old" "$best" "$now"; then
			if [ "$policy" = speed ] && [ "$old" != 0 ] && [ -n "$sample" ]; then
				eval "TRIALOLD_$radio=$old; TRIALBASE_$radio=\$sample; TRIALAT_$radio=$now"
			fi
			eval "LAST_$radio=$now; CAND_$radio=0; VOTES_$radio=0"
			return 0
		fi
	done
}

# ---------------------------------------------------------------------------------------------
# adding and removing sources

radio_busy() {   # prints the SSID of an existing upstream link on that radio
	local s dev mode dis
	for s in $(uci -q show wireless | sed -n "s/^wireless\.\([^.=]*\)=wifi-iface$/\1/p"); do
		dev=$(uci -q get "wireless.$s.device"); mode=$(uci -q get "wireless.$s.mode"); dis=$(uci -q get "wireless.$s.disabled")
		[ "$dev" = "$1" ] && [ "$mode" = sta ] && [ "$dis" != 1 ] && { uci -q get "wireless.$s.ssid"; return 0; }
	done
	return 1
}

# Accept only a driver-advertised combination with separate managed and AP
# limits. Unknown/grouped formats fail closed rather than assuming concurrency.
concurrent_ok() {
	local radio=$1 channel=$2 bssid=$3 dev phy live nsta=0 nap=0 s mode count=0
	case "$channel" in ''|*[!0-9]*) return 1 ;; esac
	echo "$bssid" | grep -qiE '^([0-9a-f]{2}:){5}[0-9a-f]{2}$' || return 1
	for s in $(uci -q show wireless | sed -n 's/^wireless\.\([^.=]*\)=wifi-iface$/\1/p'); do
		[ "$(uci -q get "wireless.$s.device")" = "$radio" ] || continue
		[ "$(uci -q get "wireless.$s.disabled")" != 1 ] || continue
		mode=$(uci -q get "wireless.$s.mode")
		case "$mode" in sta) nsta=$((nsta + 1)) ;; ap) nap=$((nap + 1)) ;; *) return 1 ;; esac
	done
	[ "$nsta" -gt 0 ] || return 1
	for dev in $(ubus call network.wireless status 2>/dev/null | jsonfilter -e "@.$radio.interfaces[*].ifname"); do
		[ -n "$phy" ] || phy=$(iw dev "$dev" info 2>/dev/null | awk '$1=="wiphy"{print "phy"$2; exit}')
		[ "$(iw dev "$dev" info 2>/dev/null | awk '$1=="type"{print $2; exit}')" = managed ] || continue
		live=$(iw dev "$dev" info 2>/dev/null | awk '$1=="channel"{print $2; exit}')
		[ "$live" = "$channel" ] || return 1
		iw dev "$dev" link 2>/dev/null | grep -q '^Connected to ' || return 1
		count=$((count + 1))
	done
	[ -n "$phy" ] && [ "$count" = "$nsta" ] || return 1
	iw phy "$phy" info 2>/dev/null | awk -v sta="$((nsta + 1))" -v ap="$nap" '
		function limit(s, tag,  x) {
			if (!match(s, tag "[[:space:]]*<=[[:space:]]*[0-9]+")) return -1
			x=substr(s,RSTART,RLENGTH); sub(/^.*<= * /,"",x); sub(/^.*<=[[:space:]]*/,"",x)
			return x+0
		}
		function test(s, m,a,t,c) {
			m=limit(s,"#[{][[:space:]]*managed[[:space:]]*[}]")
			a=limit(s,"#[{][[:space:]]*AP([[:space:]]*,[[:space:]]*mesh point)?[[:space:]]*[}]")
			t=limit(s,"total"); c=limit(s,"#channels")
			if (m>=sta && (ap==0 || a>=ap) && t>=sta+ap && c>=1) good=1
		}
		/valid interface combinations:/ { active=1; next }
		active && /^[[:space:]]*\* #/ { if (tuple!="") test(tuple); tuple=$0; next }
		active && tuple!="" && /total <=|#channels <=/ { tuple=tuple " " $0; next }
		active && tuple!="" { test(tuple); tuple=""; active=0 }
		END { if(tuple!="")test(tuple); exit !good }
	'
}

wan_zone() {
	local z nets
	for z in $(uci -q show firewall | sed -n 's/^firewall\.\([^.=]*\)=zone$/\1/p'); do
		nets=" $(uci -q get "firewall.$z.network") "
		case "$nets" in *" wwan "*|*" wan "*) echo "$z"; return 0 ;; esac
	done
	for z in $(uci -q show firewall | sed -n 's/^firewall\.\([^.=]*\)=zone$/\1/p'); do
		[ "$(uci -q get "firewall.$z.name")" = wan ] && { echo "$z"; return 0; }
	done
}

add() {
	local radio=$1 ssid=$2 key=$3 name=$4 enc=$5 expected=$6 kind=$7 channel=$8 bssid=$9 n iface sec zone busy old oldnet s other count
	[ -n "$radio" ] && [ -n "$ssid" ] || { echo '{"error":"Pick a radio and a network."}'; return 1; }
	[ "$(uci -q get "wireless.$radio")" = wifi-device ] || { echo '{"error":"No such radio."}'; return 1; }
	count=$(uci -q show junction | grep -c '=uplink$')
	[ "$count" -lt "$MAX_PROFILES" ] || { echo '{"error":"32 saved source limit reached."}'; return 1; }
	if [ "$kind" = parallel ]; then
		echo '{"error":"Parallel activation is disabled to protect local Wi-Fi. Use one active upstream per radio."}'; return 1
	elif [ "$kind" = saved ] || [ "$kind" = auto ]; then
		: # no wireless activation
	elif busy=$(radio_busy "$radio"); then
		[ -n "$expected" ] && [ "$expected" = "$busy" ] || {
			echo '{"error":"Radio already has an upstream. Confirm switching it, or select a free radio."}'; return 1;
		}
		[ "$ssid" != "$busy" ] || { echo '{"error":"That network is already configured on this radio."}'; return 1; }
		# Resolve exactly one enabled station on the chosen radio before making changes.
		for s in $(uci -q show wireless | sed -n 's/^wireless\.\([^.=]*\)=wifi-iface$/\1/p'); do
			[ "$(uci -q get "wireless.$s.device")" = "$radio" ] || continue
			[ "$(uci -q get "wireless.$s.mode")" = sta ] || continue
			[ "$(uci -q get "wireless.$s.disabled")" != 1 ] || continue
			[ -z "$old" ] || { echo '{"error":"Multiple active stations on this radio; disable the extra station first."}'; return 1; }
			old=$s
		done
		[ -n "$old" ] || { echo '{"error":"Radio configuration changed. Reopen the source picker."}'; return 1; }
		oldnet=$(uci -q get "wireless.$old.network")
		for s in $(uci -q show junction | sed -n 's/^junction\.\([^.=]*\)=uplink$/\1/p'); do
			other=$(uci -q get "junction.$s.iface")
			[ -n "$other" ] || continue
			case " $oldnet " in *" $other "*) [ "$(uci -q get "junction.$s.anchor")" != 1 ] || { echo '{"error":"Unanchor the current source before replacing it."}'; return 1; } ;; esac
		done
	elif [ -n "$expected" ]; then
		echo '{"error":"Radio configuration changed. Reopen the source picker."}'; return 1
	fi
	n=2
	while [ -n "$(uci -q get "network.wwan$n")" ]; do n=$((n + 1)); done
	iface=wwan$n
	[ -n "$enc" ] || { [ -n "$key" ] && enc=psk2 || enc=none; }
	[ -n "$name" ] || name=$ssid

	local saved=0 track=0
	case "$kind" in saved|auto) saved=1 ;; esac
	edit_begin wireless network firewall junction || return 1
	if [ "$saved" = 1 ]; then
		jr_tracks_current "$radio" && track=1
	else
		guard_begin "$radio" || { guard_abort; echo '{"error":"Wi-Fi recovery is not ready to switch this radio."}'; return 1; }
	fi
	# one uci call per value, quoted: names like "WE GUCCI" have spaces
	uci set "network.$iface=interface" || return 1
	uci set "network.$iface.proto=dhcp" || return 1
	uci set "network.$iface.metric=$((10 * n))" || return 1
	uci set "wireless.jc_$iface=wifi-iface" || return 1
	uci set "wireless.jc_$iface.device=$radio" || return 1
	uci set "wireless.jc_$iface.mode=sta" || return 1
	uci set "wireless.jc_$iface.network=$iface" || return 1
	uci set "wireless.jc_$iface.ssid=$ssid" || return 1
	uci set "wireless.jc_$iface.encryption=$enc" || return 1
	if [ -n "$key" ]; then uci set "wireless.jc_$iface.key=$key" || return 1; fi
	zone=$(wan_zone)
	if [ -n "$zone" ]; then uci add_list "firewall.$zone.network=$iface" || return 1; fi
	sec=$(uci add junction uplink) || return 1
	uci set "junction.$sec.iface=$iface" || return 1
	uci set "junction.$sec.name=$name" || return 1
	uci set "junction.$sec.managed=1" || return 1
	if [ "$kind" = auto ]; then
		uci set "junction.$sec.rotate=1" || return 1
	fi
	if [ "$kind" = saved ] || [ "$kind" = auto ]; then
		uci set "junction.$sec.enabled=0" || return 1
		uci set "wireless.jc_$iface.disabled=1" || return 1
	fi
	if [ -n "$old" ]; then
		uci set "wireless.$old.disabled=1" || return 1
		for s in $(uci -q show junction | sed -n 's/^junction\.\([^.=]*\)=uplink$/\1/p'); do
			other=$(uci -q get "junction.$s.iface")
			[ -n "$other" ] || continue
			case " $oldnet " in *" $other "*) uci set "junction.$s.enabled=0" || return 1 ;; esac
		done
	fi
	uci commit network && uci commit wireless && uci commit firewall && uci commit junction || { guard_abort; return 1; }
	if [ "$saved" = 1 ]; then
		guard_abort
		jr_sync_profile "$radio" "jc_$iface" "$track" || return 1
	else
		guard_seal || return 1
	fi
	log "added $name on $radio ($iface)"
	if [ "$kind" = saved ] || [ "$kind" = auto ]; then
		( sleep 1; /etc/init.d/junction restart ) 9>&- >/dev/null 2>&1 </dev/null &
	else
		( sleep 1; ubus call network reload; /etc/init.d/firewall reload; sleep 2; /etc/init.d/junction restart ) 9>&- >/dev/null 2>&1 </dev/null &
	fi
	printf '{"ok":true,"iface":"%s"}\n' "$iface"
}

remove() {
	local iface=$1 s managed=0 radio= active=0 zone net nets shared=0 track=0 sections=
	case "$iface" in ''|*[!A-Za-z0-9_]*) echo '{"error":"Pick a source."}'; return 1 ;; esac
	# UCI's @uplink[N] indices shift during deletion. Resolve the actual IDs.
	for s in $(uci -X -q show junction | sed -n 's/^junction\.\([^.=]*\)=uplink$/\1/p'); do
		[ "$(uci -q get "junction.$s.iface")" = "$iface" ] || continue
		sections="$sections $s"
		[ "$(uci -q get "junction.$s.managed")" != 1 ] || managed=1
	done
	[ -n "$sections" ] || { echo '{"error":"This source is already absent."}'; return 1; }
	if [ "$managed" = 1 ]; then
		case "$iface" in wwan[0-9]*) ;; *) echo '{"error":"Managed interface name is invalid."}'; return 1 ;; esac
		case "${iface#wwan}" in *[!0-9]*) echo '{"error":"Managed interface name is invalid."}'; return 1 ;; esac
		if uci -q get "wireless.jc_$iface" >/dev/null; then
			[ "$(uci -q get "wireless.jc_$iface.mode")" = sta ] &&
				[ "$(uci -q get "wireless.jc_$iface.network")" = "$iface" ] || {
				echo '{"error":"The wireless section belongs to another connection."}'; return 1;
			}
			radio=$(uci -q get "wireless.jc_$iface.device")
			jr_valid "$radio" || return 1
			[ "$(uci -q get "wireless.jc_$iface.disabled")" = 1 ] || active=1
			jr_tracks_current "$radio" && track=1
		elif ubus call "network.interface.$iface" status 2>/dev/null | jsonfilter -e '@.up' | grep -qx true; then
			# Retry after an interrupted commit with the old station still loaded.
			active=1
		fi
		edit_begin wireless network firewall junction || return 1
		for s in $(uci -q show wireless | sed -n 's/^wireless\.\([^.=]*\)=wifi-iface$/\1/p'); do
			[ "$s" != "jc_$iface" ] || continue
			case " $(uci -q get "wireless.$s.network") " in *" $iface "*) shared=1 ;; esac
		done
		if [ "$shared" = 0 ]; then
			for zone in $(uci -q show firewall | sed -n 's/^firewall\.\([^.=]*\)=zone$/\1/p'); do
				nets=$(uci -q get "firewall.$zone.network")
				case " $nets " in *" $iface "*) ;; *) continue ;; esac
				uci delete "firewall.$zone.network" || return 1
				for net in $nets; do
					[ "$net" = "$iface" ] || uci add_list "firewall.$zone.network=$net" || return 1
				done
			done
			if uci -q get "network.$iface" >/dev/null; then uci delete "network.$iface" || return 1; fi
		fi
		if [ -n "$radio" ]; then uci delete "wireless.jc_$iface" || return 1; fi
	else
		edit_begin junction || return 1
	fi
	for s in $sections; do uci delete "junction.$s" || return 1; done
	uci set junction.main.sources_initialized=1 || return 1
	if [ "$managed" = 1 ]; then
		uci commit firewall && uci commit network && uci commit wireless || return 1
		if [ -n "$radio" ]; then jr_sync_profile "$radio" "jc_$iface" "$track" || return 1; fi
	fi
	uci commit junction || return 1
	guard_abort
	for s in $(uci -q show junction | sed -n 's/^junction\.\([^.=]*\)=uplink$/\1/p'); do
		[ "$(uci -q get "junction.$s.iface")" != "$iface" ] || {
			echo '{"error":"The router still lists this source after committing the removal."}'; return 1;
		}
	done
	log "removed $iface"
	( sleep 1
	  if [ "$active" = 1 ]; then ubus call network reload; /etc/init.d/firewall reload; fi
	  /etc/init.d/junction restart
	) 9>&- >/dev/null 2>&1 </dev/null &
	echo '{"ok":true}'
}

toggle() {
	local sec=$1 enabled=$2 iface radio s
	case "$sec" in ''|*[!A-Za-z0-9_]*) return 1 ;; esac
	case "$enabled" in 0|1) ;; *) return 1 ;; esac
	[ "$(uci -q get "junction.$sec")" = uplink ] || return 1
	iface=$(uci -q get "junction.$sec.iface")
	radio=$(uci -q get "wireless.jc_$iface.device")
	if [ "$(uci -q get "junction.$sec.managed")" = 1 ] && [ -n "$radio" ]; then
		if [ "$enabled" = 1 ]; then
			for s in $(uci -q show wireless | sed -n 's/^wireless\.\([^.=]*\)=wifi-iface$/\1/p'); do
				[ "$s" != "jc_$iface" ] || continue
				[ "$(uci -q get "wireless.$s.device")" = "$radio" ] || continue
				[ "$(uci -q get "wireless.$s.mode")" = sta ] || continue
				[ "$(uci -q get "wireless.$s.disabled")" = 1 ] || {
					echo '{"error":"This radio already has an active upstream. Disable it first."}'; return 1;
				}
			done
		fi
		local disabled=$((1-enabled)) live_disabled track=0
		live_disabled=$(uci -q get "wireless.jc_$iface.disabled")
		if [ "${live_disabled:-0}" = "$disabled" ]; then
			edit_begin junction && uci set "junction.$sec.enabled=$enabled" && uci commit junction || return 1
			guard_abort
		else
			edit_begin wireless junction || return 1
			if [ "$enabled" = 1 ]; then
				guard_begin "$radio" || { guard_abort; echo '{"error":"Wi-Fi recovery is not ready to activate this source."}'; return 1; }
			else
				jr_tracks_current "$radio" && track=1
			fi
			uci set "wireless.jc_$iface.disabled=$disabled" && uci set "junction.$sec.enabled=$enabled" &&
				uci commit wireless && uci commit junction || { guard_abort; return 1; }
			if [ "$enabled" = 1 ]; then guard_seal || return 1
			else guard_abort; jr_sync_profile "$radio" "jc_$iface" "$track" || return 1; fi
			( sleep 1; ubus call network reload ) 9>&- >/dev/null 2>&1 </dev/null &
		fi
	else
		edit_begin junction && uci set "junction.$sec.enabled=$enabled" && uci commit junction || return 1
		guard_abort
	fi
	( sleep 1; /etc/init.d/junction restart ) 9>&- >/dev/null 2>&1 </dev/null &
	echo '{"ok":true}'
}

# Preserve a useful JSON reply when an individual UCI write or commit fails.
source_edit() {
	local reply rc=0
	reply=$("$@") || rc=$?
	rm -rf "$JR_RUN/edit"
	if [ -n "$reply" ]; then printf '%s\n' "$reply"
	else echo '{"error":"Could not finish saving the source configuration. Check the router log and writable storage."}'; rc=1; fi
	return "$rc"
}

[ -n "$JUNCTION_LIB" ] && . "$JUNCTION_LIB"   # test hooks only

case "$1" in
	run) run ;;
	status) cat "$STATUS" 2>/dev/null || echo '{"enabled":0,"uplinks":[]}' ;;
	add) shift; jr_locked source_edit add "$@" ;;
	check-concurrent) concurrent_ok "$2" "$3" "$4" ;;
	remove) jr_locked source_edit remove "$2" ;;
	toggle) jr_locked source_edit toggle "$2" "$3" ;;
	cleanup) cleanup ;;
	check) [ -f "$PIDFILE" ] && kill -USR1 "$(cat "$PIDFILE")" 2>/dev/null ;;
	*) echo "usage: junction run|status|add RADIO SSID [KEY] [NAME] [ENC]|remove IFACE|cleanup" >&2; exit 1 ;;
esac
