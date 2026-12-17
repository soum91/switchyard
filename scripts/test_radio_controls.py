"""Exercise radio RPCs and Junction decisions without changing a live router."""
import json
from pathlib import Path
import re
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
PLUGIN = (ROOT / 'router/switchyard').read_text()
JUNCTION = (ROOT / 'packages/luci-app-junction/files/junction.sh').read_text()


def function(source, name, shell=False):
    signature = name + '() {' if shell else 'function ' + name + '('
    start = source.index(signature)
    return source[start:source.index('\n}', start) + 2]


class RadioTests(unittest.TestCase):
    def test_rpc_scope_and_custom_power(self):
        # The selected RPC functions use the same syntax in ucode and JS. Mock UCI and external
        # commands only, so we exercise the actual setters/config reader against a saved config.
        script = r'''
const assert = require('node:assert/strict');
const config = {
  wireless: {
    radio0: {'.name':'radio0', '.type':'wifi-device', txpower:'20', channel:'6', country:'CA', rssi_reject_assoc_rssi:'-70', rssi_ignore_probe_request:'-65'},
    radio1: {'.name':'radio1', '.type':'wifi-device', txpower:'20', channel:'36', country:'CA'},
    ap0: {'.name':'ap0', '.type':'wifi-iface', device:'radio0', mode:'ap', ssid:'Test'},
  },
  junction: {main:{'.type':'junction',min_signal:'-82'}}
};
const c = {
 get: (p,s,k) => k == null ? config[p]?.[s]?.['.type'] : config[p]?.[s]?.[k],
 set: (p,s,k,v) => config[p][s][k] = v,
 delete: (p,s,k) => delete config[p][s][k],
 foreach: (p,t,fn) => Object.values(config[p]).filter(s=>s['.type']===t).forEach(fn),
 commit: () => {}
};
const cursor=()=>c, match=(v,re)=>String(v).match(re), trim=v=>v.trim(), int=v=>{const n=parseInt(v);return Number.isNaN(n)?null:n;};
const length=v=>v.length, type=v=>typeof v, push=(a,v)=>a.push(v), substr=(s,o,n)=>s.substring(o,o+n), err=error=>({error}), bg=()=>{}, hasJunction=()=>true;
// setWifi's undo guard counts access points and keeps a copy of the config
const sh=()=>'2\n', readfile=()=>'', writefile=()=>true;
const wirelessStatus=()=>({}), wifiIfaces=()=>[], guestOn=()=>false, asList=v=>v==null?[]:[v];
const initial=structuredClone(config);
assert.equal(wifiConfig().radios[0].rssi_filtered,true);
assert.equal(setWifi({sec:'radio0',txpower:'40'}).ok,true);
assert.equal(config.wireless.radio0.txpower,'40'); // exceeds advertised/live 20 dBm
assert.equal(config.wireless.radio0.channel,'6');
assert.equal(config.wireless.radio0.country,'CA');
assert.deepEqual(config.wireless.radio1,initial.wireless.radio1);
for(const value of ['-1','1.5','100','40; reboot']) {
 assert.ok(setWifi({sec:'radio0',txpower:value}).error);
 assert.equal(config.wireless.radio0.txpower,'40');
}
assert.equal(setWifi({sec:'radio0',txpower:'auto'}).ok,true);
assert.equal(config.wireless.radio0.txpower,undefined);
assert.equal(setWifi({sec:'radio0',clear_rssi:true}).ok,true);
assert.equal(wifiConfig().radios[0].rssi_filtered,false);
assert.deepEqual(config.wireless.ap0,initial.wireless.ap0);
assert.deepEqual(config.wireless.radio1,initial.wireless.radio1);
assert.equal(config.junction.main.min_signal,'-82');
for(const value of [0,-120,-82,-40]) {
 assert.equal(uplinkSet({min_signal:value}).ok,true);
 assert.equal(config.junction.main.min_signal,String(value));
}
for(const value of [-121,-39,1,0.5,'invalid']) {
 assert.ok(uplinkSet({min_signal:value}).error);
 assert.equal(config.junction.main.min_signal,'-40');
}
'''
        constants = '\n'.join(re.search(r'const ' + name + r' = .*?;', PLUGIN, re.S).group() for name in ('RADIO_OPTS', 'AP_OPTS', 'GUEST'))
        functions = '\n'.join(function(PLUGIN, n) for n in ('num', 'optOn', 'wifiConfig', 'setWifi', 'uplinkSet'))
        subprocess.run(['node'], input=constants + '\n' + functions + '\n' + script, text=True, check=True)

    def test_junction_weak_sources_and_internet_failure(self):
        functions = '\n'.join(function(JUNCTION, n, shell=True) for n in ('loss_of', 'check'))
        harness = r'''
ROUND=0 N=2 MAX_LOSS=30 DEVICE_RADIO= LINK_HOLD=300
IF_1=weak IF_2=strong NAME_1=weak NAME_2=strong
EN_1=1 EN_2=1 ANC_1=0 ANC_2=0 WCFG_1=auto WCFG_2=auto
ST_1=1 ST_2=1 H_1=111 H_2=111
facts() { UP=1; IP=192.0.2.2; GW=192.0.2.1; DEV=; RATE=100; SIG=-110; [ "$1" = strong ] && SIG=-50; return 0; }
probe() { OK=${PING_OK:-1}; }
linkq() { LQBAD=0; }
ensure_table() { :; }
log() { :; }
MIN_SIGNAL=-82
check; check; check
[ "$ST_1" = 0 ] && [ "$ST_2" = 1 ] || exit 11
MIN_SIGNAL=0
check; check; check
[ "$ST_1" = 1 ] && [ "$ST_2" = 1 ] && [ "$L_1" = 0 ] || exit 12
PING_OK=0
check; check; check
[ "$ST_1" = 0 ] && [ "$ST_2" = 0 ] || exit 13
'''
        subprocess.run(['sh'], input=functions + '\n' + harness, text=True, check=True)


if __name__ == '__main__':
    unittest.main()
