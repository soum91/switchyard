#!/bin/sh
# Junction: use several upstream connections at once and drop the ones that go bad.
#
#   junction run                 the daemon (started by /etc/init.d/junction)
#   junction status              JSON for the apps and LuCI
#   junction add RADIO SSID [KEY] [NAME] [ENC]   connect a radio to another source
#   junction remove IFACE        forget a source (and the Wi-Fi link if Junction made it)
#   junction switch SEC 1|0      turn a source on (taking over its radio, or alongside) or off
#   junction reserve [RADIO]     keep RADIO for your own devices only (no sources on it); no RADIO clears it
#   junction watch               after a change: put the old settings back if local Wi-Fi never returns
#   junction cleanup             take all routing changes back out
#
# How it works: every source keeps its own routing table (100 + n) with a default route through it.
# New connections from the LAN get a connection mark picked by a hash of device + destination, so one
# device talking to one site always uses the same source (logins and streams don't get confused),
# while different devices and sites are spread over the sources by weight. The router's own traffic
# and anything unmarked follows the best source (metric 1 default in the main table).
# A source is dropped when pings through it fail, its loss gets too high, or its signal stays under
# the floor; it comes back after it has been good for a few rounds in a row.
#
# Several sources per radio: a radio can only be on one channel, so two sources can be live on the same
# radio only when their networks are on the same channel (parallel, on by default). Otherwise one is
# live and the rest are saved. When the live one can't connect, the
# next saved one on that radio takes over (auto_switch). An anchored source is the router's main
# route whenever it works, isn't dropped for weak signal and is never replaced automatically.
# A source is also pulled when it keeps missing its network's beacons (it's about to lose the link),
# or when its radio has to resend too much of what it sends.
# device_radio: a radio kept for your own devices. Sources share airtime with everything on their radio,
# so a weak source on the radio your devices use slows all of them down.
# Every Junction Wi-Fi change keeps a copy of the old settings. If no Wi-Fi of your own is
# beaconing on any radio for 150 s after the change, the copy is put back, so a bad source can't
# lock you out of the router.

. /lib/functions.sh

RUNDIR=/var/run/junction
STATUS=/tmp/junction.json
LOG=/tmp/junction.log
PIDFILE=/var/run/junction.pid
TBASE=100        # routing table per source: 101, 102, ...
PSRC=900         # ip rule priority for "from <source address>"
PMARK=1000       # ip rule priority for "fwmark <n>"
LANIFS='"br-lan", "br-syguest"'
RB=/etc/junction-rollback      # settings from before the last Wi-Fi change, until it's confirmed
RB_WAIT=150
LOCK=/var/run/junction.lock.d   # a directory: mkdir is atomic and needs no flock binary

log() {
	local n
	echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"
	logger -t junction "$*"
	n=$(wc -l < "$LOG")
	[ "$n" -gt 300 ] && sed -i "1,$((n - 200))d" "$LOG"
}

# ---------------------------------------------------------------------------------------------
# config

N=0
add_uplink() {
	local iface name weight en man anc
	config_get iface "$1" iface
	[ -n "$iface" ] || return 0
	config_get_bool en "$1" enabled 1
	config_get name "$1" name "$iface"
	config_get weight "$1" weight auto
	config_get_bool man "$1" managed 0
	config_get_bool anc "$1" anchor 0
	N=$((N + 1))
	eval "IF_$N=\$iface; NAME_$N=\$name; WCFG_$N=\$weight; EN_$N=\$en; SEC_$N=\$1; MAN_$N=\$man; ANC_$N=\$anc"
	eval "RAD_$N=\$(radio_of \"\$iface\")"
}

load_cfg() {
	N=0
	config_load junction
	config_get_bool ENABLED main enabled 1
	config_get MODE main mode balance
	config_get INTERVAL main interval 5
	config_get MIN_SIGNAL main min_signal -82
	config_get MAX_LOSS main max_loss 30
	config_get TARGETS main target '1.1.1.1 8.8.8.8 9.9.9.9'
	config_get_bool AUTO_SWITCH main auto_switch 1
	config_get_bool PARALLEL main parallel 1
	config_get DEVICE_RADIO main device_radio ''
	config_foreach add_uplink uplink
}

# ---------------------------------------------------------------------------------------------
# How healthy source $1's Wi-Fi link is. Pings get through a bad link fine, so they can't see this;
# bulk traffic dies on it.
#   FP_<i>  smoothed % of frames the radio had to resend (mt76 reports retries as "tx failed")
#   BC_<i>  in how many of the last 12 rounds the link missed its network's beacons
# Sets LQBAD=1 and LQR (why) when either is past its limit.
linkq() {
	local i=$1 tp tf bl otp otf obl fp dp df cur bh bc
	eval "fp=\${FP_$i:-0}; otp=\$TXP_$i; otf=\$TXF_$i; obl=\$BL_$i; bh=\$BH_$i"
	LQBAD=0; LQR=
	if [ -z "$SIG" ] || [ -z "$DEV" ]; then eval "FP_$i=0; BC_$i=0"; return; fi
	set -- $(iw dev "$DEV" station dump 2>/dev/null | awk '/tx packets:/ {p += $3} /tx failed:/ {f += $3} /beacon loss:/ {b += $3} END {print p + 0, f + 0, b + 0}')
	tp=${1:-0}; tf=${2:-0}; bl=${3:-0}
	if [ -n "$otp" ] && [ "$tp" -ge "$otp" ] && [ "$tf" -ge "$otf" ]; then
		dp=$((tp - otp)); df=$((tf - otf))
		if [ $((dp + df)) -ge 50 ]; then
			cur=$(( df * 100 / (dp + df) ))
			fp=$(( (fp * 2 + cur) / 3 ))
		else
			fp=$(( fp * 9 / 10 ))   # too little traffic to judge: let it fade
		fi
	fi
	if [ -n "$obl" ] && [ "$bl" -gt "$obl" ]; then bh="${bh}1"; else bh="${bh}0"; fi
	bh=$(echo "$bh" | sed 's/.*\(............\)$/\1/')
	bc=$(echo "$bh" | tr -cd 1 | wc -c)
	eval "TXP_$i=\$tp; TXF_$i=\$tf; FP_$i=\$fp; BL_$i=\$bl; BH_$i=\$bh; BC_$i=\$bc"
	if [ "$bc" -ge "$BEACON_BAD" ]; then LQBAD=1; LQR="keeps losing contact with its network (missed beacons in $bc of the last ${#bh} checks)"
	elif [ "$fp" -ge "$LINK_FAIL" ]; then LQBAD=1; LQR="Wi-Fi link resending $fp% of frames"
	fi
}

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
	local i iface en h ok fails oks low st loss reason w man ds seen now lim anc rad fp bad hold qd any keep kw
	ROUND=$((ROUND + 1))
	i=1
	while [ "$i" -le "$N" ]; do
		eval "iface=\$IF_$i; en=\$EN_$i; h=\$H_$i; fails=\${F_$i:-0}; oks=\${O_$i:-0}; low=\${L_$i:-0}; st=\${ST_$i:-?}; bad=\${B_$i:-0}; hold=\${HOLD_$i:-0}"
		facts "$iface"
		reason=; qd=0
		eval "rad=\$RAD_$i"
		if [ "$en" != 1 ]; then
			st=0; reason=off
		elif [ -n "$DEVICE_RADIO" ] && [ "$rad" = "$DEVICE_RADIO" ]; then
			st=0; reason="its radio is kept for your devices"; h=; oks=0; fails=0
		elif [ "$UP" != 1 ] || [ -z "$IP" ] || [ -z "$GW" ]; then
			st=0; reason=down; h=; oks=0; fails=0; low=0; bad=0
			eval "man=\$MAN_$i; ds=\$DS_$i; seen=\$SEEN_$i"
			if [ "$man" = 1 ]; then
				now=$(date +%s)
				[ -n "$ds" ] || { ds=$now; eval "DS_$i=\$now"; }
				# A source that never connected is given 90 s. One that worked before is given
				# 10 minutes to come back, so a short drop upstream doesn't switch it off.
				lim=$GIVEUP; [ "$seen" = 1 ] && lim=$GIVEUP_SEEN
				eval "anc=\$ANC_$i"
				# An anchor stays put. It's only switched off if it has been down 10 minutes and no
				# Wi-Fi of yours is up on any radio, so you can still reach the router.
				[ "$anc" = 1 ] && lim=$GIVEUP_SEEN
				if [ $((now - ds)) -ge "$lim" ] && { [ "$anc" != 1 ] || [ "$(ap_count)" = 0 ]; }; then
					giveup "$i"
					en=0; reason="couldn't connect, turned off"
				elif [ "$anc" = 1 ] && [ $((now - ds)) -ge "$lim" ]; then
					reason="anchored, waiting for it ($((now - ds)) s)"
				else
					reason="connecting ($((now - ds)) s)"
				fi
			fi
		else
			eval "DS_$i=; SEEN_$i=1"
			ensure_table "$i"
			probe "$IP"
			h=$(echo "$h$OK" | sed 's/.*\(..........\)$/\1/')
			if [ "$OK" = 1 ]; then oks=$((oks + 1)); fails=0; else fails=$((fails + 1)); oks=0; fi
			eval "anc=\$ANC_$i"
			if [ "$MIN_SIGNAL" != 0 ] && [ "$anc" != 1 ] && [ -n "$SIG" ] && [ "$SIG" -lt "$MIN_SIGNAL" ]; then low=$((low + 1)); else low=0; fi
			linkq "$i"
			if [ "$anc" != 1 ] && [ "$LQBAD" = 1 ]; then bad=$((bad + 1)); eval "LQR_$i=\$LQR"; else bad=0; fi
			loss=$(loss_of "$h")
			now=$(date +%s)
			if [ "$st" = 1 ]; then
				if [ "$fails" -ge 3 ]; then st=0; reason="no internet"
				elif [ "$low" -ge 3 ]; then st=0; reason="weak signal ($SIG dBm)"
				elif [ "$bad" -ge 3 ]; then st=0; eval "reason=\$LQR_$i"; hold=$((now + LINK_HOLD))
				elif [ "${#h}" -ge 5 ] && [ "$loss" -gt "$MAX_LOSS" ]; then st=0; reason="losing $loss% of packets"
				fi
			elif [ "$st" = "?" ]; then
				# first look after start: trust one good ping so a reboot doesn't wait 15 s
				if [ "$OK" = 1 ] && [ "$low" = 0 ]; then st=1; else st=0; reason="no internet"; fi
			else
				if [ "$oks" -ge 3 ] && [ "$low" = 0 ] && [ "$bad" = 0 ] && [ "$now" -ge "$hold" ]; then
					st=1; h=111
				elif [ "$low" -gt 0 ]; then reason="weak signal ($SIG dBm)"
				elif [ "$bad" -gt 0 ]; then eval "reason=\$LQR_$i"
				elif [ "$now" -lt "$hold" ]; then reason="resting after a bad Wi-Fi link ($((hold - now)) s left)"
				else reason="no internet"
				fi
			fi
			# pulled only for signal or link quality while its pings still work: a fallback
			qd=0
			if [ "$st" = 0 ] && [ "$fails" -lt 3 ] && { [ "$low" -gt 0 ] || [ "$bad" -gt 0 ] || [ "$now" -lt "$hold" ]; }; then qd=1; fi
		fi
		eval "prev=\${ST_$i:-?}"
		# (a source kept as the last fallback flips to 0 here every round; don't log that)
		if [ "$prev" != "$st" ] && [ "$prev" != "?" ] && ! { [ "$KEPT" = "$i" ] && [ "$qd" = 1 ]; }; then
			eval "nm=\$NAME_$i"
			if [ "$st" = 1 ]; then log "$nm is back"; else log "$nm dropped: ${reason:-down}"; fi
		fi
		if [ "$st" = 1 ]; then
			eval "rad=\$RAD_$i"
			[ -z "$rad" ] || rm -f "$RUNDIR/tried.$rad"
		fi
		eval "QD_$i=\$qd"
		[ "$st" = 1 ] || eval "R_$i=\$reason"
		[ "$st" = 1 ] && eval "R_$i="
		eval "EN_$i=\$en; H_$i=\$h; F_$i=\$fails; O_$i=\$oks; L_$i=\$low; ST_$i=\$st; B_$i=\$bad; HOLD_$i=\$hold"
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
			# and by how much of the Wi-Fi link's traffic is failing
			eval "fp=\${FP_$i:-0}"
			[ "$fp" -gt 90 ] && fp=90
			w=$(( w * (100 - fp) / 100 ))
		fi
		[ "$w" -ge 1 ] 2>/dev/null || w=1
		eval "W_$i=\$w"
		i=$((i + 1))
	done
	# Never leave the router with nothing. If every source is out and some were only pulled for
	# weak signal or a lossy link while their pings still get through, keep the best of them.
	any=0; i=1
	while [ "$i" -le "$N" ]; do eval "[ \"\$ST_$i\" = 1 ] && any=1"; i=$((i + 1)); done
	if [ "$any" = 0 ]; then
		keep=0; kw=-1; i=1
		while [ "$i" -le "$N" ]; do
			eval "qd=\${QD_$i:-0}; w=\${W_$i:-0}"
			if [ "$qd" = 1 ] && [ "$w" -gt "$kw" ]; then keep=$i; kw=$w; fi
			i=$((i + 1))
		done
		if [ "$keep" != 0 ]; then
			eval "ST_$keep=1; R_$keep="
			eval "nm=\$NAME_$keep"
			[ "$KEPT" = "$keep" ] || log "kept $nm in use: it's weak, but it's the only source that works"
			KEPT=$keep
		fi
	else
		KEPT=
	fi
}

GIVEUP=90
GIVEUP_SEEN=600
LINK_FAIL=35     # a Wi-Fi link resending this % of its frames is taken out of use
BEACON_BAD=4     # as is one that missed its network's beacons in this many of the last 12 checks
LINK_HOLD=300    # and stays out at least this long, so it doesn't flap
# A radio that's trying to join a network it can't reach keeps its own Wi-Fi down while it waits,
# so a source Junction added that hasn't connected in 90 s is switched off (the app can turn it on again).
giveup() {
	local i=$1 iface sec ssid rad cand cname
	eval "iface=\$IF_$i; sec=\$SEC_$i; rad=\$RAD_$i"
	ssid=$(uci -q get "wireless.jc_$iface.ssid")
	[ -n "$ssid" ] || ssid=$iface
	mkdir -p "$RUNDIR"
	cand=
	if [ "$AUTO_SWITCH" = 1 ] && [ -n "$rad" ]; then
		echo "$sec" >> "$RUNDIR/tried.$rad"
		cand=$(standby_for "$rad" "$RUNDIR/tried.$rad")
	fi
	lock_take || return 0
	(
		rb_begin
		deactivate "$sec"
		rc=0
		if [ -n "$cand" ]; then
			echo "$cand" >> "$RUNDIR/tried.$rad"
			activate "$cand" || rc=3
		fi
		uci -q commit wireless
		uci -q commit junction
		exit "$rc"
	)
	[ "$?" = 0 ] || cand=
	lock_drop
	if [ -n "$cand" ]; then
		cname=$(uci -q get "junction.$cand.name")
		log "couldn't connect to $ssid; switching $rad to the saved source ${cname:-$cand}"
		( wifi reload; sleep 3; /etc/init.d/junction restart ) >/dev/null 2>&1 </dev/null &
	else
		rm -f "$RUNDIR/tried.$rad"
		log "couldn't connect to $ssid (wrong password, out of range, or not on that radio's band); turned it off so your own Wi-Fi on that radio comes back"
		( wifi reload ) >/dev/null 2>&1 </dev/null &
	fi
	start_watch
}

# Each source's own table, so pings from its address (and its marked connections) always leave
# through it, even while it isn't in use.
ensure_table() {
	local i=$1 t ipv dev gw
	t=$((TBASE + i))
	eval "dev=\$DEV; gw=\$GW; ipv=\$IP"
	# Only touch the table when it's actually different. Rewriting a route, even with the same one,
	# invalidates every cached route in the kernel and kicks offloaded connections back to the slow
	# path; doing that every few seconds is what made traffic crawl while Junction was on.
	ip -4 route show table "$t" default 2>/dev/null | grep -qF "default via $gw dev $dev " ||
		ip route replace default via "$gw" dev "$dev" onlink table "$t" 2>/dev/null
	eval "old=\$RULEIP_$i"
	if [ "$old" != "$ipv" ]; then
		while ip rule del pref $((PSRC + i)) 2>/dev/null; do :; done
		ip rule add from "$ipv" table "$t" pref $((PSRC + i))
		eval "RULEIP_$i=\$ipv"
	fi
	ip rule show 2>/dev/null | grep -q "^$((PMARK + i)):" || ip rule add fwmark "$i" table "$t" pref $((PMARK + i))
	if [ -w "/proc/sys/net/ipv4/conf/$dev/rp_filter" ] && [ "$(cat "/proc/sys/net/ipv4/conf/$dev/rp_filter")" != 2 ]; then
		echo 2 > "/proc/sys/net/ipv4/conf/$dev/rp_filter"
	fi
}

# ---------------------------------------------------------------------------------------------
# apply the decision

APPLIED=
apply() {
	local i st w total sig best bestw healthy map lo hi share dev gw anc
	total=0; healthy=0; best=0; bestw=0
	i=1
	while [ "$i" -le "$N" ]; do
		eval "st=\$ST_$i; w=\$W_$i"
		if [ "$st" = 1 ]; then
			healthy=$((healthy + 1))
			total=$((total + w))
			if [ "$MODE" = failover ]; then
				[ "$best" = 0 ] && best=$i
			elif [ "$w" -gt "$bestw" ]; then
				best=$i; bestw=$w
			fi
		else
			eval "dev=\$DEV_$i"
			if [ -z "$dev" ] && [ -n "$(ip -4 route show table $((TBASE + i)) 2>/dev/null)" ]; then
				ip route flush table $((TBASE + i)) 2>/dev/null
			fi
		fi
		i=$((i + 1))
	done

	# shares in whole percent, bucketed to 10 so small rate changes don't reshuffle everything
	map=; lo=0; sig="$MODE"
	if [ "$MODE" = balance ] && [ "$healthy" -ge 2 ]; then
		i=1
		while [ "$i" -le "$N" ]; do
			eval "st=\$ST_$i; w=\$W_$i"
			share=0
			if [ "$st" = 1 ]; then
				share=$(( (w * 10 + total / 2) / total * 10 ))
				[ "$share" -ge 10 ] || share=10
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
	# a working anchor is always the router's main route
	i=1
	while [ "$i" -le "$N" ]; do
		eval "st=\$ST_$i; anc=\$ANC_$i"
		if [ "$st" = 1 ] && [ "$anc" = 1 ]; then best=$i; break; fi
		i=$((i + 1))
	done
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
		eval "out=\"\$out,\\\"weight\\\":\$(jstr \"\$WCFG_$i\"),\\\"anchor\\\":\$( [ \"\$ANC_$i\" = 1 ] && echo true || echo false),\\\"share\\\":\${SHARE_$i:-0},\\\"reason\\\":\$(jstr \"\$R_$i\")}\""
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
	while [ "$i" -le 8 ]; do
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
	while :; do
		check
		apply
		write_status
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
# adding and removing sources

# ---------------------------------------------------------------------------------------------
# sources, radios and saved settings

wifi_ifaces() { uci -q show wireless | sed -n "s/^wireless\.\([^.=]*\)=wifi-iface$/\1/p"; }

sta_of() {   # network interface -> the Wi-Fi station section that carries it
	local s
	for s in $(wifi_ifaces); do
		[ "$(uci -q get "wireless.$s.network")" = "$1" ] && [ "$(uci -q get "wireless.$s.mode")" = sta ] && { echo "$s"; return 0; }
	done
	return 1
}

radio_of() { local w; w=$(sta_of "$1") && uci -q get "wireless.$w.device"; }

sec_of() {   # network interface -> junction uplink section
	local s
	for s in $(uci -q show junction | sed -n 's/^junction\.\([^.=]*\)=uplink$/\1/p'); do
		[ "$(uci -q get "junction.$s.iface")" = "$1" ] && { echo "$s"; return 0; }
	done
	return 1
}

# How many of your own access points are beaconing right now. Two independent checks (hostapd's
# own state, and the kernel's AP interfaces that have a channel); the higher count wins, so one
# check misreading can't make the router think its Wi-Fi is gone.
ap_count() {
	local o n=0 k
	for o in $(ubus -t 2 list 'hostapd.*' 2>/dev/null); do
		[ "$(ubus -t 2 call "$o" get_status 2>/dev/null | jsonfilter -e '@.status' 2>/dev/null)" = ENABLED ] && n=$((n + 1))
	done
	k=$(iw dev 2>/dev/null | awk '/^[[:space:]]*Interface/ {ap=0} /type AP/ {ap=1} /channel [0-9]/ && ap {c++; ap=0} END {print c+0}')
	[ "${k:-0}" -gt "$n" ] && n=$k
	echo "$n"
}

# lock for Wi-Fi/source edits: waits up to 10 s, clears a lock whose owner died
lock_take() {
	local i=0 pid
	while ! mkdir "$LOCK" 2>/dev/null; do
		pid=$(cat "$LOCK/pid" 2>/dev/null)
		if [ -z "$pid" ] || ! kill -0 "$pid" 2>/dev/null; then
			rm -rf "$LOCK"; continue
		fi
		i=$((i + 1)); [ "$i" -gt 10 ] && return 1
		sleep 1
	done
	echo $$ > "$LOCK/pid"
}
lock_drop() { rm -rf "$LOCK"; }

# a saved (switched off) source on radio $1 that isn't listed in file $2
standby_for() {
	local s iface w
	for s in $(uci -q show junction | sed -n 's/^junction\.\([^.=]*\)=uplink$/\1/p'); do
		[ "$(uci -q get "junction.$s.enabled")" = 0 ] || continue
		grep -qx "$s" "$2" 2>/dev/null && continue
		iface=$(uci -q get "junction.$s.iface")
		w=$(sta_of "$iface") || continue
		[ "$(uci -q get "wireless.$w.device")" = "$1" ] && { echo "$s"; return 0; }
	done
	return 1
}

# Is network $2 on the channel radio $1's live station (wifi-iface $3) is using right now? A radio can
# only be on one channel, so a second source on it only works if the answer is yes. Sets RADIO_CH and
# SCAN_CH (empty if the network wasn't found).
same_channel() {
	local net dev
	RADIO_CH=; SCAN_CH=
	net=$(uci -q get "wireless.$3.network")
	dev=$(ifstatus "$net" 2>/dev/null | jsonfilter -e '@.l3_device' 2>/dev/null)
	[ -n "$dev" ] || return 1
	RADIO_CH=$(iw dev "$dev" info 2>/dev/null | sed -n 's/.*channel \([0-9]*\).*/\1/p' | head -n 1)
	[ -n "$RADIO_CH" ] || return 1
	SCAN_CH=$(iwinfo "$dev" scan 2>/dev/null | awk -v want="$2" '
		/ESSID:/ { s = $0; sub(/.*ESSID: "/, "", s); sub(/"[[:space:]]*$/, "", s); m = (s == want) }
		/Channel:/ && m { sub(/.*Channel: /, ""); print $1; exit }')
	[ -n "$SCAN_CH" ] && [ "$SCAN_CH" = "$RADIO_CH" ]
}

# The live stations on radio $1, except wifi-iface $2.
live_stas() {
	local s
	for s in $(wifi_ifaces); do
		[ "$s" != "$2" ] && [ "$(uci -q get "wireless.$s.device")" = "$1" ] && [ "$(uci -q get "wireless.$s.mode")" = sta ] && [ "$(uci -q get "wireless.$s.disabled")" != 1 ] && echo "$s"
	done
	return 0
}

# Can network $2 run next to every live station on radio $1 (other than wifi-iface $3)?
# Only with parallel on (the default) and every one of them on that network's channel.
fits_alongside() {
	local s
	[ "$(uci -q get junction.main.parallel)" != 0 ] || return 1
	for s in $(live_stas "$1" "$3"); do same_channel "$1" "$2" "$s" || return 1; done
	return 0
}

# Turn source $1 on. If its network is on the channel its radio already uses, it runs alongside the
# live source(s) there. Otherwise the live one is switched off and kept as a saved source, unless it's
# anchored. Changes are staged, not committed. Sets ERR and returns 1 on refusal; sets ALONGSIDE or
# REPLACED to the SSID it ran next to or replaced.
activate() {
	local sec=$1 iface w rad s oi os ssid
	iface=$(uci -q get "junction.$sec.iface")
	w=$(sta_of "$iface")
	ALONGSIDE=; REPLACED=; WHY=
	if [ -n "$w" ]; then
		rad=$(uci -q get "wireless.$w.device")
		if [ "$rad" = "$(uci -q get junction.main.device_radio)" ]; then
			ERR="That radio is kept for your devices. Add the source on the other radio, or turn that off first."
			return 1
		fi
		ssid=$(uci -q get "wireless.$w.ssid")
		if [ -n "$(live_stas "$rad" "$w")" ] && fits_alongside "$rad" "$ssid" "$w"; then
			ALONGSIDE=$(for s in $(live_stas "$rad" "$w"); do uci -q get "wireless.$s.ssid"; done | head -n 1)
		else
			# why it can't run alongside, for the log
			if [ -n "$(live_stas "$rad" "$w")" ]; then
				if [ "$(uci -q get junction.main.parallel)" = 0 ]; then WHY="side by side is off"
				elif [ -z "$RADIO_CH" ]; then WHY="couldn't read the radio's channel"
				elif [ -z "$SCAN_CH" ]; then WHY="$ssid wasn't found in a scan on channel $RADIO_CH"
				else WHY="$ssid is on channel $SCAN_CH and the radio is on $RADIO_CH"
				fi
			fi
			for s in $(live_stas "$rad" "$w"); do
				oi=$(uci -q get "wireless.$s.network"); os=$(sec_of "$oi")
				if [ -n "$os" ] && [ "$(uci -q get "junction.$os.anchor")" = 1 ]; then
					ERR="$(uci -q get "junction.$os.name") is anchored on that radio"
					[ -n "$SCAN_CH" ] && ERR="$ERR on channel $RADIO_CH, and this network is on channel $SCAN_CH"
					ERR="$ERR. Un-anchor it first."
					return 1
				fi
			done
			for s in $(live_stas "$rad" "$w"); do
				uci set "wireless.$s.disabled=1"
				oi=$(uci -q get "wireless.$s.network"); os=$(sec_of "$oi")
				[ -z "$os" ] || uci set "junction.$os.enabled=0"
				REPLACED=$(uci -q get "wireless.$s.ssid")
			done
		fi
		uci set "wireless.$w.disabled=0"
	fi
	uci set "junction.$sec.enabled=1"
}

deactivate() {
	local w
	w=$(sta_of "$(uci -q get "junction.$1.iface")") && uci set "wireless.$w.disabled=1"
	uci set "junction.$1.enabled=0"
}

aps_configured() {
	local s r
	for s in $(wifi_ifaces); do
		[ "$(uci -q get "wireless.$s.mode")" = ap ] && [ "$(uci -q get "wireless.$s.disabled")" != 1 ] || continue
		r=$(uci -q get "wireless.$s.device")
		[ "$(uci -q get "wireless.$r.disabled")" != 1 ] && return 0
	done
	return 1
}

uptime_s() { cut -d. -f1 /proc/uptime; }

# Keep the settings from before a change. Only a state that had working Wi-Fi of its own is kept,
# and an older copy wins: several changes in a row roll back to the last good state.
rb_begin() {
	local at
	if [ -d "$RB" ]; then
		# a copy nobody is watching any more is stale: start over from now
		at=$(cat "$RB/at" 2>/dev/null); at=${at:-0}
		[ $(( $(uptime_s) - at )) -gt $((RB_WAIT + 60)) ] || return 0
		rm -rf "$RB"
	fi
	aps_configured || return 0
	[ "$(ap_count)" -gt 0 ] || return 0
	mkdir -p "$RB.new" || return 0
	for f in wireless network firewall junction; do cp "/etc/config/$f" "$RB.new/$f" 2>/dev/null; done
	uptime_s > "$RB.new/at"
	mv "$RB.new" "$RB"
}

start_watch() {
	[ -d "$RB" ] || return 0
	( trap '' HUP; exec /usr/sbin/junction watch ) </dev/null >/dev/null 2>&1 &
}

watch_change() {
	local at pid
	pid=$(cat /var/run/junction-watch.pid 2>/dev/null)
	[ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && return 0
	echo $$ > /var/run/junction-watch.pid
	sleep 20
	while [ -d "$RB" ]; do
		# any of your own Wi-Fi beaconing means you can reach the router: keep the change
		if [ "$(ap_count)" -gt 0 ]; then
			rm -rf "$RB"
			rm -f /var/run/junction-watch.pid
			return 0
		fi
		at=$(cat "$RB/at" 2>/dev/null); at=${at:-0}
		[ $(( $(uptime_s) - at )) -ge "$RB_WAIT" ] && break
		sleep 5
	done
	if [ -d "$RB" ]; then
		for f in wireless network firewall junction; do [ -f "$RB/$f" ] && cp "$RB/$f" "/etc/config/$f"; done
		rm -rf "$RB"
		log "none of your own Wi-Fi came back within $RB_WAIT s of a source change; put the previous settings back"
		/etc/init.d/network reload; /etc/init.d/firewall reload; wifi reload
		sleep 5
		/etc/init.d/junction restart
	fi
	rm -f /var/run/junction-watch.pid
}

# junction switch SEC 1|0
switch() {
	local sec=$1 on=$2 name
	[ "$(uci -q get "junction.$sec")" = uplink ] || { echo '{"error":"No such source."}'; return 1; }
	name=$(uci -q get "junction.$sec.name")
	ERR=; REPLACED=
	lock_take || { echo '{"error":"Another change is still being applied. Try again in a moment."}'; return 1; }
	(
		rb_begin
		if [ "$on" = 1 ]; then
			activate "$sec" || { uci -q revert wireless; uci -q revert junction; printf '{"error":%s}\n' "$(jstr "$ERR")"; exit 1; }
		else
			deactivate "$sec"
		fi
		uci commit wireless; uci commit junction
		if [ -n "$REPLACED" ]; then log "switched to ${name:-$sec}; $REPLACED is saved for later${WHY:+ (not side by side: $WHY)}"
		elif [ -n "$ALONGSIDE" ]; then log "turned ${name:-$sec} on alongside $ALONGSIDE (same channel)"
		else log "turned ${name:-$sec} $([ "$on" = 1 ] && echo on || echo off)"; fi
		printf '{"ok":true,"replaced":%s,"alongside":%s,"why":%s}\n' "$(jstr "$REPLACED")" "$(jstr "$ALONGSIDE")" "$(jstr "$WHY")"
	) || { lock_drop; return 1; }
	lock_drop
	rm -f "$RUNDIR"/tried.* 2>/dev/null
	( sleep 1; wifi reload; sleep 3; /etc/init.d/junction restart ) >/dev/null 2>&1 </dev/null &
	start_watch
}

radio_busy() {   # prints the SSID of an existing upstream link on that radio
	local s dev mode dis
	for s in $(uci -q show wireless | sed -n "s/^wireless\.\([^.=]*\)=wifi-iface$/\1/p"); do
		dev=$(uci -q get "wireless.$s.device"); mode=$(uci -q get "wireless.$s.mode"); dis=$(uci -q get "wireless.$s.disabled")
		[ "$dev" = "$1" ] && [ "$mode" = sta ] && [ "$dis" != 1 ] && { uci -q get "wireless.$s.ssid"; return 0; }
	done
	return 1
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
	local radio=$1 ssid=$2 key=$3 name=$4 enc=$5 n iface sec zone busy alongside
	[ -n "$radio" ] && [ -n "$ssid" ] || { echo '{"error":"Pick a radio and a network."}'; return 1; }
	[ "$(uci -q get "wireless.$radio")" = wifi-device ] || { echo '{"error":"No such radio."}'; return 1; }
	[ "$radio" != "$(uci -q get junction.main.device_radio)" ] || { echo '{"error":"That radio is kept for your devices. Add the source on the other radio, or turn that off first."}'; return 1; }
	busy=$(radio_busy "$radio")
	# a network on the channel this radio already uses can run alongside the live source
	alongside=
	if [ -n "$busy" ] && fits_alongside "$radio" "$ssid" ""; then alongside=$busy; busy=; fi
	n=2
	while [ -n "$(uci -q get "network.wwan$n")" ]; do n=$((n + 1)); done
	iface=wwan$n
	[ -n "$enc" ] || { [ -n "$key" ] && enc=psk2 || enc=none; }
	[ -n "$name" ] || name=$ssid

	# one uci call per value, quoted: names like "WE GUCCI" have spaces
	uci set "network.$iface=interface"
	uci set "network.$iface.proto=dhcp"
	uci set "network.$iface.metric=$((10 * n))"
	uci set "wireless.jc_$iface=wifi-iface"
	uci set "wireless.jc_$iface.device=$radio"
	uci set "wireless.jc_$iface.mode=sta"
	uci set "wireless.jc_$iface.network=$iface"
	uci set "wireless.jc_$iface.ssid=$ssid"
	uci set "wireless.jc_$iface.encryption=$enc"
	[ -n "$key" ] && uci set "wireless.jc_$iface.key=$key"
	# a radio that already has a live source keeps it; this one is saved for later
	[ -n "$busy" ] && uci set "wireless.jc_$iface.disabled=1"
	zone=$(wan_zone)
	[ -n "$zone" ] && uci add_list "firewall.$zone.network=$iface"
	sec=$(uci add junction uplink)
	uci set "junction.$sec.iface=$iface"
	uci set "junction.$sec.name=$name"
	uci set "junction.$sec.managed=1"
	if [ -n "$busy" ]; then
		uci set "junction.$sec.enabled=0"
		uci commit network; uci commit wireless; uci commit firewall; uci commit junction
		log "saved $name on $radio ($iface) for later; $busy stays live"
		( sleep 1; /etc/init.d/network reload; /etc/init.d/firewall reload; sleep 2; /etc/init.d/junction restart ) >/dev/null 2>&1 </dev/null &
		printf '{"ok":true,"iface":"%s","saved":true,"live":%s}\n' "$iface" "$(jstr "$busy")"
		return 0
	fi
	rb_begin
	uci commit network; uci commit wireless; uci commit firewall; uci commit junction
	log "added $name on $radio ($iface)${alongside:+ alongside $alongside (same channel)}"
	( sleep 1; /etc/init.d/network reload; /etc/init.d/firewall reload; wifi reload; sleep 2; /etc/init.d/junction restart ) >/dev/null 2>&1 </dev/null &
	start_watch
	printf '{"ok":true,"iface":"%s","alongside":%s}\n' "$iface" "$(jstr "$alongside")"
}

# junction reserve [RADIO]: keep RADIO for your own devices. Every source on it is switched off (and
# kept as a saved source); Junction won't add or turn on sources there until this is cleared.
reserve() {
	local radio=$1 s oi os n=0
	if [ -n "$radio" ]; then
		[ "$(uci -q get "wireless.$radio")" = wifi-device ] || { echo '{"error":"No such radio."}'; return 1; }
	fi
	lock_take || { echo '{"error":"Another change is still being applied. Try again in a moment."}'; return 1; }
	if [ -n "$radio" ]; then
		[ -n "$(live_stas "$radio" "")" ] && rb_begin
		for s in $(live_stas "$radio" ""); do
			uci set "wireless.$s.disabled=1"
			oi=$(uci -q get "wireless.$s.network"); os=$(sec_of "$oi")
			[ -z "$os" ] || uci set "junction.$os.enabled=0"
			n=$((n + 1))
		done
		uci set "junction.main.device_radio=$radio"
		log "kept $radio for your devices; switched off $n source(s) on it"
	else
		uci -q delete junction.main.device_radio
		log "no radio is kept for devices any more"
	fi
	uci commit wireless; uci commit junction
	lock_drop
	if [ "$n" -gt 0 ]; then
		( sleep 1; wifi reload; sleep 3; /etc/init.d/junction restart ) >/dev/null 2>&1 </dev/null &
		start_watch
	else
		( sleep 1; /etc/init.d/junction restart ) >/dev/null 2>&1 </dev/null &
	fi
	printf '{"ok":true,"off":%d}\n' "$n"
}

remove() {
	local iface=$1 s managed zone found=
	lock_take || { echo '{"error":"Another change is still being applied. Try again in a moment."}'; return 1; }
	trap lock_drop EXIT
	for s in $(uci -q show junction | sed -n 's/^junction\.\([^.=]*\)=uplink$/\1/p'); do
		[ "$(uci -q get "junction.$s.iface")" = "$iface" ] || continue
		found=1
		managed=$(uci -q get "junction.$s.managed")
		uci delete "junction.$s"
	done
	[ -n "$found" ] || { echo '{"error":"That source isn'"'"'t in Junction."}'; return 1; }
	if [ "$managed" = 1 ]; then
		rb_begin
		uci -q delete "wireless.jc_$iface"
		uci -q delete "network.$iface"
		zone=$(wan_zone)
		[ -n "$zone" ] && uci -q del_list "firewall.$zone.network=$iface"
		uci commit wireless; uci commit network; uci commit firewall
	fi
	uci commit junction
	log "removed $iface"
	( sleep 1; [ "$managed" = 1 ] && { /etc/init.d/network reload; /etc/init.d/firewall reload; wifi reload; }; /etc/init.d/junction restart ) >/dev/null 2>&1 </dev/null &
	[ "$managed" = 1 ] && start_watch
	echo '{"ok":true}'
}

[ -n "$JUNCTION_LIB" ] && . "$JUNCTION_LIB"   # test hooks only

case "$1" in
	run) run ;;
	status) cat "$STATUS" 2>/dev/null || echo '{"enabled":0,"uplinks":[]}' ;;
	add) shift; add "$@" ;;
	remove) remove "$2" ;;
	switch) switch "$2" "$3" ;;
	reserve) reserve "$2" ;;
	watch) watch_change ;;
	cleanup) cleanup ;;
	check) [ -f "$PIDFILE" ] && kill -USR1 "$(cat "$PIDFILE")" 2>/dev/null ;;
	*) echo "usage: junction run|status|add RADIO SSID [KEY] [NAME] [ENC]|remove IFACE|switch SEC 1|0|reserve [RADIO]|watch|cleanup" >&2; exit 1 ;;
esac
