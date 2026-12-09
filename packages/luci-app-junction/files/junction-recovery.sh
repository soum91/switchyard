#!/bin/sh
# Independent AP recovery; snapshots contain credentials and must stay root-only.
JR_DIR=${JR_DIR:-/etc/junction-recovery}
JR_RUN=${JR_RUN:-/var/run/junction-recovery}

jr_now() { cut -d. -f1 /proc/uptime; }
jr_log() { logger -t junction-recovery "$*"; }
jr_valid() { case "$1" in ''|*[!A-Za-z0-9_]*) return 1 ;; esac; }
jr_init() {
	umask 077
	mkdir -p "$JR_DIR" "$JR_RUN"
	chmod 700 "$JR_DIR" "$JR_RUN"
}
# Stock OpenWrt BusyBox omits the optional timeout applet. Keep command
# deadlines self-contained rather than silently skipping every health check.
jr_timeout() {
	local seconds=$1 pid timer sleeper rc=0
	shift
	"$@" & pid=$!
	(
		sleeper=
		trap '[ -z "$sleeper" ] || kill "$sleeper" 2>/dev/null; exit 0' TERM INT
		sleep "$seconds" & sleeper=$!
		wait "$sleeper" || exit 0
		kill -TERM "$pid" 2>/dev/null || exit 0
		sleep 1 & sleeper=$!
		wait "$sleeper" || exit 0
		kill -KILL "$pid" 2>/dev/null || :
	) & timer=$!
	wait "$pid" || rc=$?
	kill "$timer" 2>/dev/null || :
	wait "$timer" 2>/dev/null || :
	return "$rc"
}
jr_radios() { uci -X -q show wireless | sed -n 's/^wireless\.\([^.=]*\)=wifi-device$/\1/p'; }
jr_sections() {
	local s
	printf '%s\n' "$1"
	for s in $(uci -X -q show wireless | sed -n 's/^wireless\.\([^.=]*\)=wifi-iface$/\1/p'); do
		[ "$(uci -q get "wireless.$s.device")" != "$1" ] || printf '%s\n' "$s"
	done
}
jr_config() {
	local names
	names=$(jr_sections "$1" | tr '\n' ' ')
	# Export/import preserves UCI lists and quoting (including apostrophes in
	# SSIDs/keys). Never eval a configuration value as shell source.
	uci -n export wireless | awk -v names="$names" '
		BEGIN { n=split(names,a," "); for(i=1;i<=n;i++) wanted[a[i]]=1 }
		$1=="config" { section=$3; gsub(/\047/,"",section); keep=(section in wanted) }
		$1=="package" || keep { print }
	'
}
jr_hash() { jr_config "$1" | sha256sum | cut -d' ' -f1; }
jr_expected() {
	local s
	[ "$(uci -q get "wireless.$1.disabled")" != 1 ] || return 1
	for s in $(jr_sections "$1"); do
		[ "$(uci -q get "wireless.$s.mode")" = ap ] || continue
		[ "$(uci -q get "wireless.$s.disabled")" != 1 ] && return 0
	done
	return 1
}
# A configured iw interface alone is insufficient: hostapd must be beaconing.
# Unknown RPC results are 'unknown', never evidence of an outage.
jr_health() {
	local j names n info reply state s found=0 expected=0 cac=0
	JR_HEALTH_REASON=status-unavailable
	j=$(jr_timeout 5 ubus call network.wireless status 2>/dev/null) || return 2
	[ -n "$(printf '%s' "$j" | jsonfilter -e "@.$1")" ] || return 2
	names=$(printf '%s' "$j" | jsonfilter -e "@.$1.interfaces[*].ifname")
	for s in $(jr_sections "$1"); do
		[ "$(uci -q get "wireless.$s.mode")" = ap ] || continue
		[ "$(uci -q get "wireless.$s.disabled")" = 1 ] || expected=$((expected+1))
	done
	for n in $names; do
		case "$n" in *[!A-Za-z0-9_.-]*|'') continue ;; esac
		info=$(jr_timeout 3 iw dev "$n" info 2>/dev/null) || continue
		printf '%s\n' "$info" | grep -q 'type AP$' || continue
		reply=$(jr_timeout 3 ubus call "hostapd.$n" get_status 2>/dev/null) || continue
		state=$(printf '%s' "$reply" | jsonfilter -e '@.status')
		[ "$(printf '%s' "$reply" | jsonfilter -e '@.dfs.cac_active')" != true ] || cac=1
		[ "$state" != ENABLED ] || found=$((found + 1))
	done
	[ "$expected" -eq 0 ] && return 1
	[ "$found" -ne "$expected" ] || { JR_HEALTH_REASON=healthy; return 0; }
	[ "$cac" = 0 ] || { JR_HEALTH_REASON=dfs-check; return 2; }
	JR_HEALTH_REASON=ap-missing
	return 1
}
jr_snapshot() {
	local r=$1 tmp="$JR_DIR/$1.new" s
	jr_valid "$r" || return 1
	[ -z "$(uci changes wireless)" ] || return 1
	rm -rf "$tmp"
	mkdir -m 700 "$tmp" || return 1
	jr_sections "$r" > "$tmp/sections"
	jr_config "$r" > "$tmp/config"
	[ -s "$tmp/config" ] || return 1
	# Atomic directory replacement is serialized by the command lock.
	rm -rf "$JR_DIR/$r.old"
	[ ! -d "$JR_DIR/$r" ] || mv "$JR_DIR/$r" "$JR_DIR/$r.old"
	sha256sum "$tmp/config" | cut -d' ' -f1 > "$tmp/hash"
	mv "$tmp" "$JR_DIR/$r" || return 1
	rm -rf "$JR_DIR/$r.old"
}
jr_begin() {
	local r=$1 now alive
	jr_valid "$r" && [ "$(uci -q get "wireless.$r")" = wifi-device ] || return 1
	[ "$(uci -q get junction.main.recovery_enabled)" != 0 ] || return 1
	now=$(jr_now); alive=$(cat "$JR_RUN/alive" 2>/dev/null || true)
	case "$alive" in ''|*[!0-9]*) return 1 ;; esac
	[ $((now-alive)) -le 20 ] || return 1
	[ ! -f "$JR_DIR/$r/pending" ] || return 1
	# Do not start a wireless edit from an already broken or intentionally off AP.
	jr_expected "$r" || return 3
	jr_health "$r" || return 1
	jr_snapshot "$r" || return 1
	printf '%s\n' "$now" > "$JR_DIR/$r/pending"
	jr_hash "$r" > "$JR_DIR/$r/expected"
	# Only watches after 'seal'; a killed writer is handled by the unsealed timeout.
	printf '%s\n' "$now" > "$JR_RUN/$r.down"
	jr_log "$r: protected wireless operation started"
}
# A profile-only edit can proceed while the watchdog observes an earlier change.
# Rebase just that station in the rollback image. Keep the AP and other stations
# from the original image, even if the radio is currently down.
jr_sync_profile() {
	local r=$1 section=$2 track=$3 snapshot="$JR_DIR/$1/config" tmp="$JR_DIR/$1/config.edit"
	if [ -s "$snapshot" ]; then
		awk -v id="'$section'" '/^config / {skip=($3==id)} !skip' "$snapshot" > "$tmp" || return 1
		if [ "$(uci -q get "wireless.$section.device")" = "$r" ]; then
			uci -n export wireless > "$JR_RUN/profile.export" || return 1
			awk -v id="'$section'" '/^config / {keep=($3==id)} keep' "$JR_RUN/profile.export" >> "$tmp" || return 1
			rm -f "$JR_RUN/profile.export"
		fi
		mv "$tmp" "$snapshot" || return 1
		sha256sum "$snapshot" | cut -d' ' -f1 > "$JR_DIR/$r/hash"
	fi
	if [ "$track" = 1 ]; then
		jr_hash "$r" > "$JR_DIR/$r/expected.new" && mv "$JR_DIR/$r/expected.new" "$JR_DIR/$r/expected"
	fi
}
jr_tracks_current() {
	[ -f "$JR_DIR/$1/pending" ] && [ -f "$JR_DIR/$1/sealed" ] &&
		[ "$(jr_hash "$1")" = "$(cat "$JR_DIR/$1/expected")" ]
}
jr_seal() {
	jr_valid "$1" || return 1
	[ -f "$JR_DIR/$1/pending" ] || return 1
	jr_hash "$1" > "$JR_DIR/$1/expected"
	: > "$JR_DIR/$1/sealed"
	rm -f "$JR_RUN/$1.good"
}
jr_pause() {
	# Restart/stop Junction and turn off rotation, but keep this watchdog alive.
	uci -q set junction.main.enabled=0
	uci -q set junction.main.rotation_mode=off
	uci -q commit junction
	/etc/init.d/junction stop >/dev/null 2>&1
}
jr_restore() {
	local r=$1 s stage="$JR_RUN/$1.restore" before
	jr_valid "$r" && [ -s "$JR_DIR/$r/config" ] || return 1
	[ -z "$(uci changes wireless)" ] || return 1
	before=$(jr_hash "$r")
	rm -rf "$stage"; mkdir -m 700 "$stage" || return 1
	for s in $(jr_sections "$r"); do uci -t "$stage" -q delete "wireless.$s"; done
	if ! uci -t "$stage" -m import wireless < "$JR_DIR/$r/config"; then rm -rf "$stage"; return 1; fi
	if [ "$before" != "$(jr_hash "$r")" ] || [ -n "$(uci changes wireless)" ]; then rm -rf "$stage"; return 1; fi
	uci -t "$stage" commit wireless || { rm -rf "$stage"; return 1; }
	rm -rf "$stage"
	jr_pause
	rm -f "$JR_DIR/$r/pending" "$JR_DIR/$r/sealed" "$JR_RUN/$r.down" "$JR_RUN/$r.good"
	printf 'restored\n' > "$JR_RUN/$r.action"
	printf '%s\n' "$(jr_now)" > "$JR_RUN/$r.attempt"
	jr_hash "$r" > "$JR_RUN/$r.observed"
	jr_timeout 15 wifi reconf "$r" >/dev/null 2>&1
	jr_log "$r: restored wireless snapshot; Junction and rotation stopped"
}
jr_rescue() {
	local r=$1 s stage="$JR_RUN/$1.rescue" before
	jr_valid "$r" && [ "$(uci -q get "wireless.$r")" = wifi-device ] || return 1
	[ -z "$(uci changes wireless)" ] || return 1
	# Last resort: keep the saved SSID/key/LAN, enable APs, pause all STA
	# interfaces on THIS radio so a failed upstream cannot suppress beaconing.
	# Keep intentionally disabled guest/secondary APs disabled.
	local has_ap=0
	for s in $(jr_sections "$r"); do
		[ "$(uci -q get "wireless.$s.mode")" = ap ] || continue
		[ "$(uci -q get "wireless.$s.disabled")" = 1 ] || has_ap=1
	done
	[ "$has_ap" = 1 ] || return 1
	before=$(jr_hash "$r")
	rm -rf "$stage"; mkdir -m 700 "$stage" || return 1
	uci -t "$stage" set "wireless.$r.disabled=0"
	for s in $(jr_sections "$r"); do
		case "$(uci -q get "wireless.$s.mode")" in
			ap) : ;;
			sta) uci -t "$stage" set "wireless.$s.disabled=1" ;;
		esac
	done
	if [ "$before" != "$(jr_hash "$r")" ] || [ -n "$(uci changes wireless)" ]; then rm -rf "$stage"; return 1; fi
	uci -t "$stage" commit wireless || { rm -rf "$stage"; return 1; }
	rm -rf "$stage"
	jr_pause
	rm -f "$JR_DIR/$r/pending" "$JR_DIR/$r/sealed" "$JR_RUN/$r.down"
	printf 'ap-only\n' > "$JR_RUN/$r.action"
	printf '%s\n' "$(jr_now)" > "$JR_RUN/$r.attempt"
	jr_hash "$r" > "$JR_RUN/$r.observed"
	jr_timeout 15 wifi reconf "$r" >/dev/null 2>&1
	jr_log "$r: AP-only rescue; upstream clients paused on this radio"
}
jr_tick_radio() {
	local r=$1 now=$2 hash observed since good rc action pending=0
	hash=$(jr_hash "$r")
	observed=$(cat "$JR_RUN/$r.observed" 2>/dev/null || true)
	[ ! -f "$JR_DIR/$r/pending" ] || pending=1
	if [ "$pending" = 1 ]; then
		# A writer may die between begin and seal. Its pre-change snapshot is
		# still available; after 60s allow a rollback even with disabled=1.
		if [ -f "$JR_DIR/$r/sealed" ] && [ "$hash" != "$(cat "$JR_DIR/$r/expected")" ]; then
			# An external edit supersedes the Junction transaction (intentional off).
			rm -f "$JR_DIR/$r/pending" "$JR_DIR/$r/sealed" "$JR_RUN/$r.down"
			jr_log "$r: recovery transaction cancelled after external wireless edit"
			pending=0
		fi
	fi
	if [ "$pending" = 0 ]; then
		if [ "$hash" != "$observed" ]; then
			printf '%s\n' "$hash" > "$JR_RUN/$r.observed"
			rm -f "$JR_RUN/$r.down" "$JR_RUN/$r.good" "$JR_RUN/$r.action" "$JR_RUN/$r.attempt"
		fi
		# Never fight a manually disabled radio or AP.
		jr_expected "$r" || { printf 'off\n' > "$JR_RUN/$r.observation"; rm -f "$JR_RUN/$r.down"; return 0; }
	fi
	rc=0; jr_health "$r" || rc=$?
	printf '%s\n' "$JR_HEALTH_REASON" > "$JR_RUN/$r.observation"
	[ "$rc" != 2 ] || { rm -f "$JR_RUN/$r.down" "$JR_RUN/$r.good"; return 0; }
	if [ "$rc" = 0 ]; then
		rm -f "$JR_RUN/$r.down"
		good=$(cat "$JR_RUN/$r.good" 2>/dev/null || true)
		[ -n "$good" ] || { printf '%s\n' "$now" > "$JR_RUN/$r.good"; return 0; }
		[ $((now-good)) -ge 15 ] || return 0
		if [ "$pending" = 1 ]; then
			# Wait until the writer has completed before accepting the result.
			if [ ! -f "$JR_DIR/$r/sealed" ]; then
				[ $((now-$(cat "$JR_DIR/$r/pending"))) -ge 60 ] || return 0
			fi
			rm -f "$JR_DIR/$r/pending" "$JR_DIR/$r/sealed"
			jr_log "$r: wireless change confirmed; AP beaconing"
		fi
		# A recovered radio resets retry budgeting only after 15s of health.
		rm -f "$JR_RUN/$r.action" "$JR_RUN/$r.attempt"
		[ "$hash" = "$(cat "$JR_DIR/$r/hash" 2>/dev/null || true)" ] && return 0
		if jr_snapshot "$r"; then
			printf '%s\n' "$hash" > "$JR_RUN/$r.observed"
		else
			printf 'snapshot-blocked\n' > "$JR_RUN/$r.observation"
		fi
		return 0
	fi
	rm -f "$JR_RUN/$r.good"
	since=$(cat "$JR_RUN/$r.down" 2>/dev/null || true)
	[ -n "$since" ] || { printf '%s\n' "$now" > "$JR_RUN/$r.down"; return 0; }
	[ $((now-since)) -ge 60 ] || return 0
	[ -z "$(uci changes wireless)" ] || return 0
	action=$(cat "$JR_RUN/$r.action" 2>/dev/null || true)
	if [ "$pending" = 1 ]; then
		jr_restore "$r"
	elif [ -z "$action" ]; then
		# No configuration mutation: start an expected-on radio after an outage.
		printf 'retry\n' > "$JR_RUN/$r.action"
		printf '%s\n' "$now" > "$JR_RUN/$r.attempt"
		jr_timeout 15 wifi up "$r" >/dev/null 2>&1
		jr_log "$r: AP missing for 60s; requested radio startup"
	elif [ "$action" != ap-only ] && [ $((now-$(cat "$JR_RUN/$r.attempt"))) -ge 60 ]; then
		jr_rescue "$r"
	fi
}
jr_tick() {
	local r now
	now=$(jr_now)
	printf '%s\n' "$now" > "$JR_RUN/alive"
	[ "$(uci -q get junction.main.recovery_enabled)" != 0 ] || return 0
	for r in $(jr_radios); do jr_valid "$r" && jr_tick_radio "$r" "$now"; done
}
jr_status() {
	local r sep='' state age since now alive observation running=false
	now=$(jr_now)
	alive=$(cat "$JR_RUN/alive" 2>/dev/null || true)
	case "$alive" in ''|*[!0-9]*) ;; *) [ $((now-alive)) -gt 20 ] || running=true ;; esac
	printf '{"running":%s,"enabled":%s,"radios":[' "$running" "$([ "$(uci -q get junction.main.recovery_enabled)" != 0 ] && echo true || echo false)"
	for r in $(jr_radios); do
		jr_valid "$r" || continue
		observation=$(cat "$JR_RUN/$r.observation" 2>/dev/null || true); observation=${observation:-warming-up}
		state=$(cat "$JR_RUN/$r.action" 2>/dev/null || true); state=${state:-$observation}
		[ ! -f "$JR_DIR/$r/pending" ] || state=protected-change
		since=$(cat "$JR_RUN/$r.down" 2>/dev/null || true); age=0
		[ -z "$since" ] || age=$((now-since))
		printf '%s{"radio":"%s","state":"%s","observation":"%s","down_seconds":%s,"backup":%s}' "$sep" "$r" "$state" "$observation" "$age" "$([ -s "$JR_DIR/$r/config" ] && echo true || echo false)"
		sep=,
	done
	printf ']}\n'
}
# One kernel lock covers the entire writer, including begin, commit and seal.
# A killed process releases its descriptor. A normal tick can no longer make a
# concurrent user command fail just because the two arrived at the same time.
jr_locked() {
	jr_init || return 1
	jr_with_fd "$@" 9>"$JR_RUN/config.lock"
}
jr_with_fd() {
	local n=0 rc=0
	while ! flock -n 9; do
		[ "$1" != jr_tick ] || return 0
		n=$((n+1))
		[ "$n" -le 8 ] || { echo '{"error":"Another router configuration write is still running. Retry shortly."}'; return 1; }
		sleep 1
	done
	"$@" || rc=$?
	flock -u 9
	return "$rc"
}
jr_boot() {
	local r
	jr_init
	for r in $(jr_radios); do
		# Recover a snapshot rename interrupted by power loss.
		if [ ! -d "$JR_DIR/$r" ] && [ -d "$JR_DIR/$r.old" ]; then mv "$JR_DIR/$r.old" "$JR_DIR/$r"; fi
		if [ -f "$JR_DIR/$r/pending" ]; then
			printf '%s\n' "$(jr_now)" > "$JR_RUN/$r.down"
			printf '%s\n' "$(jr_now)" > "$JR_DIR/$r/pending"
		fi
	done
}
[ -z "$JUNCTION_RECOVERY_LIB" ] || { . "$JUNCTION_RECOVERY_LIB"; return 0 2>/dev/null || exit 0; }
case "$1" in
	run)
		jr_locked jr_boot
		while :; do "$0" tick; sleep 5; done ;;
	status) jr_status ;;
	begin|seal|restore|rescue) jr_locked "jr_$1" "$2" ;;
	tick) jr_locked jr_tick ;;
	*) exit 1 ;;
esac
