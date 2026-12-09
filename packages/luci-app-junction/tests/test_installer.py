#!/usr/bin/env python3
"""Exercise APK selection without touching a real router or downloading files."""
from pathlib import Path
import os
import subprocess
import tempfile
import unittest

class Installer(unittest.TestCase):
    def check_selection(self, force, assets):
        source=(Path(__file__).resolve().parents[1]/'install.sh').read_text().split('# No package:')[0]
        with tempfile.TemporaryDirectory() as d:
            calls=Path(d)/'calls'
            stubs='''wget() {
    printf '%s\\n' "$*" >> "$CALLS"
    case "$*" in *api.github*) printf '{}';; *) return 1;; esac
}
jsonfilter() { cat >/dev/null; printf '%s\\n' "$ASSETS"; }
apk() { echo 'unexpected APK execution' >&2; return 1; }
'''
            env=os.environ | {'JUNCTION_SOURCE_ONLY':str(force),'ASSETS':assets,'CALLS':str(calls)}
            result=subprocess.run(['sh','-c',stubs+source+'\n'+'printf "SELECTED=%s\\n" "$url"'],env=env,text=True,capture_output=True,check=True)
            return result.stdout, calls.read_text() if calls.exists() else ''
    def test_old_package_is_never_selected(self):
        out,_=self.check_selection(0,'https://example.invalid/luci-app-junction-1.0-build-15.apk')
        self.assertIn('SELECTED=\n',out)
    def test_current_recovery_package_selected(self):
        url='https://example.invalid/luci-app-junction-1.1.3-build-21.apk'
        out,_=self.check_selection(0,'https://example.invalid/luci-app-junction-1.0-build-15.apk\n'+url)
        self.assertIn('SELECTED='+url,out)
    def test_pre_fix_1_1_package_is_never_selected(self):
        out,_=self.check_selection(0,'https://example.invalid/luci-app-junction-1.1-build-18.apk')
        self.assertIn('SELECTED=\n',out)
    def test_older_1_1_1_package_is_never_selected(self):
        out,_=self.check_selection(0,'https://example.invalid/luci-app-junction-1.1.1-build-19.apk')
        self.assertIn('SELECTED=\n',out)
    def test_previous_delete_regression_package_is_rejected(self):
        out,_=self.check_selection(0,'https://example.invalid/luci-app-junction-1.1.2-build-20.apk')
        self.assertIn('SELECTED=\n',out)
    def test_forced_source_does_not_query_or_install_apk(self):
        out,calls=self.check_selection(1,'https://example.invalid/luci-app-junction-1.1.3-build-21.apk')
        self.assertEqual(calls,'')
        self.assertIn('SELECTED=\n',out)

if __name__=='__main__': unittest.main(verbosity=2)
