"""Offline wrapper tests. Fake Restic; no cloud calls or real backup data."""
import json, os, pathlib, subprocess, tempfile, unittest
SCRIPT = pathlib.Path(__file__).resolve().parents[1] / 'scripts/multicloud-backup.sh'

class WrapperTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = pathlib.Path(self.tmp.name)
        self.log = self.root / 'calls.jsonl'
        fake = self.root / 'restic'
        fake.write_text('''#!/usr/bin/env python3
import json, os, sys
with open(os.environ['TEST_LOG'], 'a') as f:
    f.write(json.dumps({'args':sys.argv[1:], 'password_file':bool(os.environ.get('RESTIC_PASSWORD_FILE')), 'aws':bool(os.environ.get('AWS_ACCESS_KEY_ID')), 'azure':bool(os.environ.get('AZURE_ACCOUNT_KEY'))})+'\\n')
sys.exit(1 if os.environ.get('TEST_FAIL_AZURE') and sys.argv[2].startswith('azure:') else 0)
''')
        fake.chmod(0o700)
        self.data = self.root / 'data with spaces'; self.data.mkdir()
        self.config = self.root / 'config.sh'
        lines = ['AWS_REPO=s3:example.invalid/example/restic', 'AZURE_REPO=azure:example:/restic', 'GCS_REPO=gs:example:/restic', 'export AWS_ACCESS_KEY_ID=TEST_ONLY', 'export AZURE_ACCOUNT_KEY=TEST_ONLY', f'SOURCES=("{self.data}")', 'BACKUP_HOST=test-host']
        for name in ('AWS','AZURE','GCS'):
            pw=self.root/(name+'.pass'); pw.write_text('TEST_ONLY\n'); pw.chmod(0o600)
            lines.append(f'{name}_PASSWORD_FILE="{pw}"')
        self.config.write_text('\n'.join(lines)+'\n'); self.config.chmod(0o600)
        self.env = dict(os.environ, HOME=str(self.root), XDG_STATE_HOME=str(self.root/'state'), PATH=str(self.root)+':'+os.environ['PATH'], MCB_CONFIG=str(self.config), TEST_LOG=str(self.log))
    def run_cmd(self,*args,**extra):
        return subprocess.run(['bash',str(SCRIPT),*args],env=dict(self.env,**extra),capture_output=True,text=True)
    def calls(self):
        return [json.loads(s) for s in self.log.read_text().splitlines()] if self.log.exists() else []
    def test_backup(self):
        r=self.run_cmd('backup'); self.assertEqual(r.returncode,0,r.stderr)
        calls=self.calls(); self.assertEqual(len(calls),3)
        self.assertTrue(all(c['args'][-1]==str(self.data) and c['password_file'] for c in calls))
        self.assertEqual([(c['aws'],c['azure']) for c in calls],[(True,False),(False,True),(False,False)])
        self.assertNotIn('TEST_ONLY',r.stdout+r.stderr)
    def test_provider_failure_continues(self):
        r=self.run_cmd('backup',TEST_FAIL_AZURE='1'); self.assertNotEqual(r.returncode,0); self.assertEqual(len(self.calls()),3)
    def test_preview_is_non_destructive(self):
        self.assertEqual(self.run_cmd('retention-preview').returncode,0)
        self.assertTrue(all('--dry-run' in c['args'] and '--prune' not in c['args'] for c in self.calls()))
    def test_apply_requires_confirmation(self):
        self.assertNotEqual(self.run_cmd('retention-apply','aws').returncode,0); self.assertEqual(self.calls(),[])
        self.assertEqual(self.run_cmd('retention-apply','aws','--confirm').returncode,0); self.assertIn('--prune',self.calls()[0]['args'])
    def test_restore_refuses_existing(self):
        self.assertNotEqual(self.run_cmd('restore','aws','latest',str(self.data)).returncode,0); self.assertEqual(self.calls(),[])
    def test_restore_new_target(self):
        target=self.root/'restore'; self.assertEqual(self.run_cmd('restore','aws','latest',str(target)).returncode,0); self.assertTrue(target.is_dir())
    def test_insecure_config(self):
        self.config.chmod(0o644); self.assertNotEqual(self.run_cmd('backup').returncode,0); self.assertEqual(self.calls(),[])
    def test_init_one_provider(self):
        self.assertEqual(self.run_cmd('init','gcs').returncode,0); self.assertEqual(len(self.calls()),1); self.assertTrue(self.calls()[0]['args'][1].startswith('gs:'))

if __name__=='__main__': unittest.main(verbosity=2)
