#!/bin/sh
set -eu
# Load only the pure helpers and the read-only radio safety gate.
src=packages/luci-app-junction/files/junction.sh
eval "$(sed -n '/^rotation_radio_ok() {/,/^}/p; /^rotation_signal() {/,/^}/p; /^rotation_better() {/,/^}/p' "$src")"
MIN_SIGNAL=-82
ROTATE_MARGIN=12
rotation_better 0 '' -70
! rotation_better 0 '' -90
! rotation_better 1 -70 -60
rotation_better 1 -75 -60
! rotation_better 1 -75 ''
sample='Cell 01 - Address: AA:BB:CC:DD:EE:01
 ESSID: "Other"
 Signal: -40 dBm
Cell 02 - Address: AA:BB:CC:DD:EE:02
 ESSID: "Target"
 Signal: -70 dBm
Cell 03 - Address: AA:BB:CC:DD:EE:03
 ESSID: "Target"
 Signal: -61 dBm'
[ "$(rotation_signal "$sample" Target '')" = -61 ]
[ "$(rotation_signal "$sample" Target aa:bb:cc:dd:ee:02)" = -70 ]
[ -z "$(rotation_signal "$sample" Missing '')" ]
uci() {
	case "$*" in
		'-q get wireless.radio0') echo wifi-device ;;
		'-q get wireless.radio0.disabled') echo 0 ;;
		'-q show junction') echo 'junction.s1=uplink' ;;
		'-q get junction.s1.anchor') echo "$ANCHOR" ;;
		'-q get junction.s1.iface') echo wwan2 ;;
		'-q show wireless') echo 'wireless.jc_wwan2=wifi-iface' ;;
		'-q get wireless.jc_wwan2.device') echo radio0 ;;
		'-q get wireless.jc_wwan2.mode') echo sta ;;
		'-q get wireless.jc_wwan2.disabled') echo "$DISABLED" ;;
		'-q get wireless.jc_wwan2.network') echo wwan2 ;;
		*) return 1 ;;
	esac
}
ANCHOR=1 DISABLED=0
! rotation_radio_ok radio0 wwan2
ANCHOR=0
rotation_radio_ok radio0 wwan2
! rotation_radio_ok radio0 ''
DISABLED=1
rotation_radio_ok radio0 ''
echo 'rotation decision and anchor gate tests passed'

# Execute the full rotation loop with no profiles and with an eligible radio
# blocked by an anchor, exercising dynamic cooldown and failure fields.
eval "$(sed -n '/^rotate_sources() {/,/^}/p' "$src")"
ROTATE_SCAN=60 ROTATE_COOLDOWN=180 ROTATE_RETRY=300 ROTATE_FAIL=30
ROTATION_MODE=auto
N=0 NEXT_ROTATION=0
rotate_sources
N=1 RAD_1=radio0 ROT_1=1 AN_1=0 MAN_1=1 EN_1=1 IF_1=wwan2 ST_1=0 SIG_1=-75
ANCHOR=1 DISABLED=0 NEXT_ROTATION=0
rotate_sources
echo 'rotation loop smoke tests passed'

eval "$(sed -n '/^speed_parse() {/,/^}/p; /^speed_below() {/,/^}/p; /^speed_improved() {/,/^}/p' "$src")"
[ "$(speed_parse 0 '200 2000000 1250000')" = 10.000 ]
[ "$(speed_parse 28 '200 100000 10000')" = 0.080 ]
! speed_parse 0 '403 2000000 1250000'
! speed_parse 0 '200 100 100'
! speed_parse 7 '200 2000000 1250000'
speed_below 9.5 10
! speed_below 10 10
! speed_below '' 10
speed_improved 11 10
! speed_improved 9 10
! speed_improved '' 10
ROTATION_MODE=off NEXT_ROTATION=0
rotate_sources
[ "$NEXT_ROTATION" = 0 ]
echo 'speed probe parsing, comparison and global disable tests passed'

# Ordinary health checks are read-only with respect to Wi-Fi configuration.
check_body="$(sed -n '/^check() {/,/^}/p' "$src")"
! printf '%s\n' "$check_body" | grep -Eq 'giveup|uci (set|commit)|wifi reload|ifdown'
echo 'health checks preserve wireless configuration'
