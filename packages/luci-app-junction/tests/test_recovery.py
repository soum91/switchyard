#!/usr/bin/env python3
"""Run the actual recovery shell against a simulated UCI/ubus/iw router.
No host network, /etc configuration, real radios or sleeps are used.
"""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[1] / 'files/junction-recovery.sh'
MOCK = r'''#!/usr/bin/env python3
import json, os, sys, shlex
from pathlib import Path
root = Path(os.environ['FIXTURE'])
a = sys.argv[1:]; name = Path(sys.argv[0]).name
s = json.loads((root/'state').read_text())
def save(): (root/'state').write_text(json.dumps(s))
if name == 'uci':
    stage=None
    while a and a[0].startswith('-'):
        flag=a.pop(0)
        if flag=='-P': stage=Path(a.pop(0))/'delta.json'
        elif flag=='-c': a.pop(0)
    if stage and stage.exists(): s['config']=json.loads(stage.read_text())
    def uci_save():
        if stage:
            stage.parent.mkdir(parents=True,exist_ok=True)
            stage.write_text(json.dumps(s['config']))
        else: save()
    def quote(v): return "'"+v.replace("'", "'\\''")+"'"
    op=a.pop(0); arg=a[0] if a else ''
    if op=='get':
        if arg not in s['config']: sys.exit(1)
        v=s['config'][arg]; print(' '.join(v) if isinstance(v,list) else v)
    elif op=='show':
        for k,v in s['config'].items():
            if k==arg or k.startswith(arg+'.'):
                print(k+'='+(v if k.count('.')==1 else ' '.join(quote(x) for x in v) if isinstance(v,list) else quote(v)))
    elif op=='export':
        print('package '+arg)
        for k,v in s['config'].items():
            if not k.startswith(arg+'.') or k.count('.')!=1: continue
            print('\nconfig '+v+' '+quote(k.split('.')[1]))
            for option,value in s['config'].items():
                if not option.startswith(k+'.'): continue
                for x in value if isinstance(value,list) else [value]:
                    print('\t'+('list' if isinstance(value,list) else 'option')+' '+option.split('.')[-1]+' '+quote(x))
    elif op=='import':
        section=None
        try:
            for line in sys.stdin:
                parts=shlex.split(line)
                if not parts: continue
                if parts[0]=='config':
                    section=parts[2]; s['config'][arg+'.'+section]=parts[1]
                elif parts[0] in ('option','list'):
                    key=arg+'.'+section+'.'+parts[1]
                    if parts[0]=='list': s['config'].setdefault(key,[]).append(parts[2])
                    else: s['config'][key]=parts[2]
                elif parts[0]!='package': sys.exit(1)
        except (IndexError,ValueError): sys.exit(1)
        uci_save()
    elif op=='changes':
        if s.get('dirty'): print('wireless.external=1')
    elif op=='set':
        k,v=arg.split('=',1); s['config'][k]=v; uci_save()
    elif op=='delete':
        for k in list(s['config']):
            if k==arg or k.startswith(arg+'.'): del s['config'][k]
        uci_save()
    elif op=='commit':
        save()
        if stage and stage.exists(): stage.unlink()
    else: sys.exit(1)
elif name=='ubus':
    if a[1]=='network.wireless':
        if s.get('unknown'): sys.exit(1)
        print(json.dumps({r: {'interfaces': [{'ifname': r+'-ap0'}]} for r in ['radio0','radio1']}))
    else:
        r=a[1].split('.')[1].split('-')[0]
        if s.get(r, 'up')=='missing': sys.exit(1)
        print(json.dumps({'status': 'ENABLED' if s.get(r, 'up')=='up' else 'DISABLED', 'dfs': {'cac_active': s.get(r)=='cac'}}))
elif name=='iw':
    print('Interface '+a[1]+'\n\ttype AP')
elif name=='jsonfilter':
    data=json.load(sys.stdin); path=a[1]
    parts=path[2:].split('.')
    try:
        for part in parts:
            if part=='interfaces[*]':
                data=data['interfaces']; break
            data=data[part]
        if isinstance(data,list):
            print('\n'.join(x['ifname'] for x in data))
        elif isinstance(data,dict): print(json.dumps(data))
        elif isinstance(data,bool): print('true' if data else 'false')
        else: print(data)
    except (KeyError,TypeError): sys.exit(1)
elif name=='wifi':
    with (root/'actions').open('a') as f: f.write(' '.join(a)+'\n')
else: sys.exit(1)
'''


class Recovery(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        (self.root/'bin').mkdir()
        for cmd in ('uci', 'ubus', 'iw', 'jsonfilter', 'wifi'):
            f=self.root/'bin'/cmd; f.write_text(MOCK); f.chmod(0o755)
        cfg = {'junction.main.recovery_enabled': '1', 'junction.main.enabled': '1'}
        for r in ('radio0','radio1'):
            cfg.update({f'wireless.{r}': 'wifi-device', f'wireless.{r}.disabled': '0',
                f'wireless.{r}.country': 'CA', f'wireless.ap_{r}': 'wifi-iface',
                f'wireless.ap_{r}.device': r, f'wireless.ap_{r}.mode': 'ap',
                f'wireless.ap_{r}.ssid': "AP with spaces and ' quote", f'wireless.ap_{r}.key': 'secret-pass',
                f'wireless.ap_{r}.disabled': '0', f'wireless.ap_{r}.maclist': ['00:11:22:33:44:55','66:77:88:99:AA:BB'], f'wireless.sta_{r}': 'wifi-iface',
                f'wireless.sta_{r}.device': r, f'wireless.sta_{r}.mode': 'sta',
                f'wireless.sta_{r}.disabled': '0'})
        self.state={'config': cfg, 'radio0': 'up', 'radio1': 'up'}
        self.save()
        self.env = os.environ | {'FIXTURE': str(self.root), 'JR_DIR': str(self.root/'persistent'),
            'JR_RUN': str(self.root/'runtime'), 'PATH': str(self.root/'bin')+':'+os.environ['PATH']}
        self.runsh('jr_init')
    def tearDown(self): self.tmp.cleanup()
    def save(self): (self.root/'state').write_text(json.dumps(self.state))
    def reload(self): self.state=json.loads((self.root/'state').read_text())
    def runsh(self, code, now=100):
        script = f'''
JUNCTION_RECOVERY_LIB=/dev/null
. '{SOURCE}'
jr_now() {{ echo {now}; }}
jr_log() {{ printf '%s\\n' "$*" >> "$FIXTURE/log"; }}
jr_pause() {{ uci set junction.main.enabled=0; uci set junction.main.rotation_mode=off; }}
{code}
'''
        result = subprocess.run(['sh', '-eu', '-c', script], env=self.env, text=True, capture_output=True)
        if result.returncode: self.fail(f'Shell failed ({result.returncode}): {result.stderr}\n{code}')
        return result.stdout
    def tick(self, now): self.runsh('jr_tick', now)
    def begin(self):
        self.runsh('jr_tick; jr_begin radio0', 100)
    def action(self):
        p=self.root/'actions'; return p.read_text() if p.exists() else ''
    def disabled_profile(self):
        self.state['config'].update({'wireless.jc_wwan2': 'wifi-iface',
            'wireless.jc_wwan2.device': 'radio0', 'wireless.jc_wwan2.mode': 'sta',
            'wireless.jc_wwan2.disabled': '1', 'network.wwan2': 'interface',
            'junction.saved': 'uplink', 'junction.saved.iface': 'wwan2',
            'junction.saved.managed': '1', 'junction.saved.enabled': '0'})
        self.state['radio0']='down'; self.save()
    def forget_gate(self, code):
        body=SOURCE.read_text().split('jr_forget() {',1)[1].split('\njr_seal()',1)[0]
        body='jr_forget() {'+body.replace('JUNCTION_INACTIVE_EDIT=1 /usr/sbin/junction remove', 'forget_callback')
        return self.runsh(body+'\nforget_callback() { echo CALLED; }\n'+code)
    def test_inactive_removal_gate_does_not_need_healthy_ap_or_heartbeat(self):
        self.disabled_profile()
        self.assertIn('CALLED', self.forget_gate('jr_forget wwan2'))
        self.assertEqual(self.action(), '')
    def test_inactive_removal_gate_blocks_pending_change(self):
        self.disabled_profile()
        d=self.root/'persistent/radio0'; d.mkdir(parents=True); (d/'pending').touch()
        self.assertNotIn('CALLED', self.forget_gate('! jr_forget wwan2'))
    def test_inactive_removal_gate_blocks_active_source_and_unsaved_changes(self):
        self.disabled_profile()
        self.state['config']['wireless.jc_wwan2.disabled']='0'; self.save()
        self.assertNotIn('CALLED', self.forget_gate('! jr_forget wwan2'))
        self.state['config']['wireless.jc_wwan2.disabled']='1'; self.state['dirty']=True; self.save()
        self.assertNotIn('CALLED', self.forget_gate('! jr_forget wwan2'))
    def test_inactive_remove_deletes_profile_without_radio_reload(self):
        self.disabled_profile()
        source=(SOURCE.parent/'junction.sh').read_text()
        extract=lambda name: name+'() {'+source.split(name+'() {',1)[1].split('\n}',1)[0]+'\n}'
        code='\n'.join(extract(n) for n in ('uci','guard_abort','remove'))
        code=code.replace('/var/run/junction-uci',str(self.root/'staging'))
        code=code.replace('/etc/init.d/network reload','record network').replace('/etc/init.d/firewall reload','record firewall').replace('/etc/init.d/junction restart','record junction')
        code+='\nrecord() { echo "$1" >> "$FIXTURE/calls"; }\nsleep() { :; }\nlog() { :; }\nwan_zone() { :; }\nJUNCTION_INACTIVE_EDIT=1\nremove wwan2\nwait\n'
        out=self.runsh(code); self.reload()
        self.assertIn('"ok":true',out)
        self.assertNotIn('junction.saved',self.state['config'])
        self.assertNotIn('wireless.jc_wwan2',self.state['config'])
        self.assertNotIn('network.wwan2',self.state['config'])
        self.assertEqual((self.root/'calls').read_text(),'junction\n')
        self.assertEqual(self.action(),'')
        self.assertEqual(self.state['config']['wireless.sta_radio1.disabled'],'0')
    def test_sixty_second_retry_and_bounded_ap_only_fallback(self):
        self.tick(100); self.tick(115)  # establish healthy snapshot
        self.state['radio0']='down'; self.save()
        self.tick(120); self.tick(179)
        self.assertEqual(self.action(), '')
        self.tick(180)
        self.assertEqual(self.action(), 'up radio0\n')
        self.tick(239); self.assertEqual(self.action(), 'up radio0\n')
        self.tick(240); self.reload()
        self.assertEqual(self.action(), 'up radio0\nreload radio0\n')
        self.assertEqual(self.state['config']['wireless.sta_radio0.disabled'], '1')
        self.assertEqual(self.state['config']['wireless.sta_radio1.disabled'], '0')
        self.tick(400); self.assertEqual(self.action().count('reload'), 1)
    def test_failed_junction_change_rolls_back_disabled_radio(self):
        self.begin()
        self.state['config']['wireless.radio0.disabled']='1'
        self.state['config']['wireless.ap_radio0.ssid']='broken'
        self.state['radio0']='down'; self.save()
        self.runsh('jr_seal radio0', 101)
        self.tick(159); self.assertEqual(self.action(), '')
        self.tick(160); self.reload()
        self.assertEqual(self.state['config']['wireless.radio0.disabled'], '0')
        self.assertEqual(self.state['config']['wireless.ap_radio0.ssid'], "AP with spaces and ' quote")
        self.assertEqual(self.state['config']['wireless.ap_radio0.key'], 'secret-pass')
        self.assertEqual(self.state['config']['wireless.ap_radio0.maclist'], ['00:11:22:33:44:55','66:77:88:99:AA:BB'])
        self.assertEqual(self.state['config']['junction.main.enabled'], '0')
        self.assertEqual(self.action(), 'reload radio0\n')
    def test_healthy_transaction_confirmed_after_stable_period(self):
        self.begin(); self.runsh('jr_seal radio0', 101)
        self.tick(105)
        self.assertTrue((self.root/'persistent/radio0/pending').exists())
        self.tick(120)
        self.assertFalse((self.root/'persistent/radio0/pending').exists())
        self.assertEqual(self.action(), '')
    def test_intentional_disable_is_not_reenabled(self):
        self.tick(100); self.tick(115)
        self.state['config']['wireless.radio0.disabled']='1'; self.state['radio0']='down'; self.save()
        self.tick(120); self.tick(300)
        self.assertEqual(self.action(), '')
    def test_manual_edit_supersedes_pending_transaction(self):
        self.begin(); self.runsh('jr_seal radio0', 101)
        self.state['config']['wireless.radio0.disabled']='1'; self.state['radio0']='down'; self.save()
        self.tick(110); self.tick(300)
        self.assertEqual(self.action(), '')
        self.assertFalse((self.root/'persistent/radio0/pending').exists())
    def test_writer_crash_before_seal_can_still_restore(self):
        self.begin(); self.state['radio0']='down'
        self.state['config']['wireless.radio0.disabled']='1'; self.save()
        self.tick(160); self.reload()
        self.assertEqual(self.state['config']['wireless.radio0.disabled'], '0')
        self.assertEqual(self.action(), 'reload radio0\n')
    def test_unsealed_writer_died_without_breaking_ap(self):
        self.begin(); self.tick(115); self.tick(160)
        self.assertFalse((self.root/'persistent/radio0/pending').exists())
        self.assertEqual(self.action(), '')
    def test_unavailable_ubus_never_triggers_recovery(self):
        self.tick(100); self.state['unknown']=True; self.save()
        self.tick(120); self.tick(300); self.assertEqual(self.action(), '')
    def test_external_unsaved_changes_block_restore(self):
        self.begin(); self.state['radio0']='down'; self.state['dirty']=True; self.save()
        self.tick(160); self.assertEqual(self.action(), '')
    def test_ap_disabled_with_radio_enabled_is_respected(self):
        self.tick(100); self.state['config']['wireless.ap_radio0.disabled']='1'; self.state['radio0']='down'; self.save()
        self.tick(120); self.tick(300); self.assertEqual(self.action(), '')
    def test_snapshot_refresh_and_secret_redaction(self):
        self.tick(100); self.tick(115)
        before=(self.root/'persistent/radio0/config').stat().st_mtime_ns
        self.tick(130)
        self.assertEqual(before,(self.root/'persistent/radio0/config').stat().st_mtime_ns)
        self.state['config']['wireless.ap_radio0.ssid']='Updated'; self.save()
        self.tick(140); self.tick(155)
        self.assertIn('Updated',(self.root/'persistent/radio0/config').read_text())
        status=self.runsh('jr_status',160)
        self.assertEqual(len(json.loads(status)['radios']),2)
        self.assertNotIn('secret-pass',status)
        self.assertEqual((self.root/'persistent').stat().st_mode & 0o777,0o700)
    def test_begin_fails_without_live_watchdog_or_with_pending(self):
        self.runsh('! jr_begin radio0')
        self.begin(); self.runsh('! jr_begin radio0')
    def test_manual_ap_only_rescue_and_scoped_restore(self):
        self.tick(100); self.tick(115)
        other={k:v for k,v in self.state['config'].items() if 'radio1' in k}
        self.runsh('jr_rescue radio0')
        self.reload()
        self.assertEqual(self.state['config']['wireless.sta_radio0.disabled'],'1')
        self.assertEqual(other,{k:v for k,v in self.state['config'].items() if 'radio1' in k})
    def test_failed_ap_after_restore_falls_back_without_restart_loop(self):
        self.begin(); self.state['radio0']='down'; self.save(); self.runsh('jr_seal radio0',101)
        self.tick(160); self.tick(165); self.tick(225); self.tick(400)
        self.assertEqual(self.action(), 'reload radio0\nreload radio0\n')

    def test_dfs_checks_do_not_trigger_radio_restarts(self):
        self.tick(100); self.state['radio0']='cac'; self.save()
        self.tick(120); self.tick(300); self.assertEqual(self.action(), '')
    def test_rescue_preserves_intentionally_disabled_guest_ap(self):
        self.state['config'].update({'wireless.guest':'wifi-iface', 'wireless.guest.mode':'ap',
            'wireless.guest.device':'radio0','wireless.guest.disabled':'1'})
        self.save(); self.runsh('jr_rescue radio0'); self.reload()
        self.assertEqual(self.state['config']['wireless.guest.disabled'],'1')
    def test_all_wireless_mutation_entrypoints_arm_guard_before_writes(self):
        import re
        text=SOURCE.with_name('junction.sh').read_text()
        for name in ('add','remove','toggle','rotation_activate'):
            body=re.search(r'^'+name+r'\(\) \{.*?^}',text,re.M|re.S).group()
            self.assertIn('guard_begin',body,name)
            self.assertLess(body.index('guard_begin'),body.index('uci set') if 'uci set' in body else body.index('uci delete'),name)
            self.assertIn('guard_seal',body,name)
        rpc=(SOURCE.parents[3]/'router/switchyard').read_text()
        body=rpc.split('function uplinkSet(a) {')[1].split('function uplinkAdd(a) {')[0]
        self.assertNotIn("c.set('wireless'",body)
        self.assertIn('/usr/sbin/junction toggle',body)

    def test_reboot_rebases_pending_timer_and_restores_snapshot(self):
        import shutil
        self.begin(); self.state['radio0']='down'
        self.state['config']['wireless.radio0.disabled']='1'; self.save()
        self.runsh('jr_seal radio0',101)
        shutil.rmtree(self.root/'runtime')
        self.runsh('jr_boot',5)
        self.tick(64); self.assertEqual(self.action(), '')
        self.tick(65); self.reload()
        self.assertEqual(self.action(),'reload radio0\n')
        self.assertEqual(self.state['config']['wireless.radio0.disabled'],'0')
    def test_interrupted_snapshot_rename_recovers_backup_on_boot(self):
        self.tick(100); self.tick(115)
        (self.root/'persistent/radio0').rename(self.root/'persistent/radio0.old')
        self.runsh('jr_boot',5)
        self.assertTrue((self.root/'persistent/radio0/config').exists())

    def test_stock_openwrt_without_optional_timeout_applet(self):
        timeout=self.root/'bin/timeout'
        timeout.write_text('#!/bin/sh\necho timeout-unavailable >&2\nexit 127\n')
        timeout.chmod(0o755)
        self.tick(100); self.tick(115)
        self.assertTrue((self.root/'persistent/radio0/config').exists())
        self.assertTrue((self.root/'persistent/radio1/config').exists())
        status=json.loads(self.runsh('jr_status',120))
        self.assertTrue(all(r['backup'] for r in status['radios']))
        self.assertTrue(all(r['observation']=='healthy' for r in status['radios']))
    def test_portable_deadline_stops_command_ignoring_term(self):
        import time
        start=time.monotonic()
        self.runsh('! jr_timeout 1 sh -c \'trap "" TERM; exec sleep 30\'')
        self.assertLess(time.monotonic()-start,8)
    def test_portable_deadline_preserves_command_exit_status(self):
        self.runsh('rc=0; jr_timeout 3 sh -c "exit 7" || rc=$?; [ "$rc" = 7 ]')


if __name__ == '__main__': unittest.main(verbosity=2)
