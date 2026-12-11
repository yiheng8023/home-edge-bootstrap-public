"""Offline guardrails for service preferences, subscriptions and router transactions."""
import contextlib
import copy
import datetime as dt
import io
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import subprocess
import sys
import tempfile
import unittest
from types import SimpleNamespace
from unittest import mock

sys.dont_write_bytecode = True
import route_merlin as adapter
import route_policy as policy
import route_regions as regions

ROOT = Path(__file__).resolve().parents[1]
CLI = runpy.run_path(str(ROOT / 'scripts/service-routes.py'))
CATALOG = CLI['load'](ROOT / 'config/service-regions.json')
TODAY = dt.date(2026, 12, 11)


def graph():
    return {'SG [AI]': dict(type='Http', alive=True, delay=130),
            '香港快线': dict(type='Http', alive=True, delay=10),
            '🇯🇵 Tokyo': dict(type='Http', alive=True, delay=40),
            'Pool': dict(type='URLTest', alive=True, now='SG [AI]', all=['SG [AI]']),
            'Manual': dict(type='Selector', alive=True, now='香港快线', all=['香港快线', 'Pool'])}


def sample():
    return dict(snapshot_hash='a' * 64, managed=[], previous=None, nodes=graph(),
                rules=[['Match', '', 'Manual']], overlay=[])


class Review(unittest.TestCase):
    def setUp(self):
        self.data = sample()
        self.catalog = copy.deepcopy(CATALOG)
        for row in self.catalog['services'].values():
            row.update(reviewed=TODAY.isoformat(), listed=['SG', 'JP'], unlisted=['HK'])
        self.prefs = {'version': 1, 'services': {'openai': ['SG', 'JP'], 'anthropic': 'recommend', 'gemini': 'keep'}}

    def decision(self, key='openai', days=0):
        return policy.plan(self.catalog, self.prefs, adapter.normalize(self.data), TODAY + dt.timedelta(days=days))[key]

    def test_watch_has_no_routing_authority(self):
        before = self.decision()
        entry = dict(name='openai', probe_state='region_denied', probe_reason='explicit_region_rejection',
                     dependencies=['endpoint_responded'])
        self.data['watch'] = [entry, dict(entry, name='\x1b]8;;bad'), dict(entry, dependencies=['https://private'])]
        facts = adapter.normalize(self.data)
        self.assertEqual(facts['watch'], [['openai', 'region_denied', 'explicit_region_rejection', 'endpoint_responded']])
        self.assertEqual(before, self.decision())

    def test_new_subscription_and_new_hardware(self):
        self.assertEqual(self.decision()['target'], 'Pool')
        self.data['nodes'].pop('Pool')
        self.data['nodes'].pop('SG [AI]')
        self.data['nodes']['Manual']['all'] = ['香港快线']
        self.data['nodes']['Singapore 09'] = dict(type='Http', alive=True)
        self.assertEqual(self.decision()['target'], 'Singapore 09')
        self.data['nodes']['Singapore 09']['alive'] = False
        self.assertEqual(self.decision()['target_region'], 'JP')
        self.data['nodes']['🇯🇵 Tokyo']['alive'] = False
        self.assertEqual(self.decision()['reason'], 'no_candidate')

    def test_manual_hold_and_ambiguity(self):
        self.assertIsNone(self.decision('gemini')['target'])
        self.data['nodes']['Pool']['all'].append('香港快线')
        self.assertEqual(self.decision()['target'], 'SG [AI]')
        self.data['nodes']['Pool']['all'].append('Pool')
        self.assertNotEqual(self.decision()['target'], 'Pool')
        self.assertEqual(policy.region('日本 SG', self.catalog['aliases']), 'mixed')
        self.assertEqual(policy.region('印度尼西亚 2', self.catalog['aliases']), 'ID')
        self.assertIsNone(policy.region('BASIC AI', self.catalog['aliases']))
        for name in ('bad,x', 'bad\nx', 'bad#x', 'bad"y', '\033[0m'):
            self.assertFalse(policy.label(name))

    def test_policy_age_withdrawal_and_addition(self):
        self.assertEqual(self.decision(days=91)['reason'], 'stale')
        self.assertEqual(self.decision(days=-1)['reason'], 'stale')
        self.catalog = regions.refresh(self.catalog, 'openai', TODAY, lambda _: {'JP'})
        self.assertEqual(self.decision()['target_region'], 'JP')
        self.assertEqual(self.decision('anthropic')['target_region'], 'SG')
        self.catalog = regions.refresh(self.catalog, 'openai', TODAY, lambda _: {'HK'})
        self.assertEqual(self.decision()['reason'], 'no_verified_region')
        self.catalog = regions.refresh(self.catalog, 'openai', TODAY, lambda _: {'SG'})
        self.assertEqual(self.decision()['target'], 'Pool')

    def test_invalid_data_and_page(self):
        policy.validate(CATALOG, self.prefs)
        for value in (['ZZ'], [], ['SG', 'SG'], 'auto'):
            self.prefs['services']['openai'] = value
            with self.assertRaises(ValueError):
                self.decision()
        with self.assertRaises(ValueError):
            CLI['unique']([('openai', 1), ('openai', 2)])
        names = ['Albania', 'Mexico', 'Zambia'] + list(regions.NAMES.values()) + [str(i) for i in range(130)] + ['Zimbabwe']
        html = ''.join('<li>' + n + '</li>' for n in names)
        self.assertEqual(regions.extract(html), set(regions.NAMES))
        for invalid in ('<p>Sign in</p>', html * 2, html.replace('Zambia', ''), html[:100]):
            with self.assertRaises(ValueError):
                regions.extract(invalid)

    def test_rules_and_ownership(self):
        self.data['rules'].insert(0, ['RuleSet', 'provider', 'Pool'])
        self.assertEqual(self.decision()['reason'], 'unresolved')
        self.data['rules'].pop(0)
        self.data['overlay'] = ['DOMAIN-SUFFIX,openai.com,Pool']
        self.assertEqual(self.decision()['reason'], 'drift')
        self.data['overlay'] = []
        self.data['nodes']['Edge-openai'] = self.data['nodes']['Manual']
        self.data['rules'].insert(0, ['DomainSuffix', 'openai.com', 'Edge-openai'])
        self.assertEqual(self.decision()['reason'], 'managed_elsewhere')
        self.data['managed'] = adapter.changes(self.data, {'anthropic': 'Pool'})
        new = adapter.changes(self.data, {'openai': 'SG [AI]'})
        self.assertEqual(new[:4], self.data['managed'])
        self.assertEqual(adapter.release(dict(managed=new), 'openai'), self.data['managed'])
        with self.assertRaises(ValueError):
            adapter.validate_block(new[:-1])
        self.assertNotIn('DOMAIN,accounts.google.com', adapter.profile('gemini'))

    def test_keep_reports_boot_drift_and_split_endpoints(self):
        host = 'geminiweb-pa.clients6.google.com'
        self.data['rules'].insert(0, ['Domain', host, 'Pool'])
        self.data['overlay'] = ['DOMAIN,' + host + ',Edge-gemini']
        item = self.decision('gemini')
        self.assertEqual(item['reason'], 'drift')
        self.assertIsNone(item['target'])
        self.assertIsNone(item['region'])
        self.assertEqual(item['endpoints'][host], ('Pool', 'SG'))
        self.assertEqual(item['endpoints']['gemini.google.com'], ('Manual', 'HK'))
        self.data['overlay'] = []
        item = self.decision('gemini')
        self.assertEqual((item['state'], item['reason'], item['target']), ('split', 'keep', None))

    def test_no_write_without_confirmation(self):
        args = SimpleNamespace(lang='en', router='demo@example.invalid', preferences=None)
        with mock.patch.object(adapter, 'inspect', return_value=(self.data, adapter.normalize(self.data))), \
                mock.patch.object(adapter, 'commit') as commit, contextlib.redirect_stdout(io.StringIO()), \
                mock.patch.dict(CLI['review'].__globals__, prompt=mock.Mock(side_effect=['1', 'apply'])):
            for row in self.catalog['services'].values():
                row['reviewed'] = dt.date.today().isoformat()
            CLI['review'](args, self.catalog, self.prefs, 'status')
            CLI['review'](args, self.catalog, self.prefs, 'apply')
            commit.assert_not_called()

    def test_portable_preferences(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / 'routes.json'
            CLI['save'](p, self.prefs)
            self.assertEqual(CLI['load'](p), self.prefs)
            self.assertNotIn('Pool', p.read_text())
            self.assertEqual(list(p.parent.iterdir()), [p])

    def test_submenu_returns_input_to_parent(self):
        commands = []
        if os.name == 'nt':
            commands.append(['powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass',
                             '-File', str(ROOT / 'scripts/tui.ps1'), '-Language', 'en'])
        else:
            commands.append(['sh', str(ROOT / 'scripts/tui.sh'), '--lang', 'en'])
        for command in commands:
            proc = subprocess.run(command, input=b'A\nH\nL\n0\nL\n0\n',
                                  capture_output=True, timeout=30, cwd=ROOT.parent)
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn(b'SERVICE_ROUTING.md', proc.stdout)
            self.assertIn(b'language=zh-CN', proc.stdout)
            self.assertNotIn(b'Interrupted', proc.stdout)

    @unittest.skipUnless(shutil.which('jq'), 'jq required for merge fixtures')
    def test_missing_rule_and_empty_pool(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            for node, pattern, expected in [('A', 'A', True), ('B', 'A', False), ('A', 'B', False)]:
                base = {'proxies': [{'name': 'A'}, {'name': 'B'}], 'rules': ['DOMAIN,x.invalid,' + node],
                        'proxy-groups': [{'name': 'Pool', 'type': 'url-test', 'proxies': ['A']}]}
                argv = ['jq', '-n']
                for key, data in [('base', base), ('subscription', {'proxies': [{'name': 'A'}]}),
                                  ('filters', {'Pool': pattern}), ('snapshot', {'proxies': {}})]:
                    path = root / key
                    path.write_text(json.dumps(data))
                    argv.extend(['--slurpfile', key, str(path)])
                proc = subprocess.run(argv + ['-f', str(ROOT / 'scripts/subscription-merge.jq')], capture_output=True)
                self.assertEqual(proc.returncode == 0, expected, proc.stderr)


FAKE_HTTP = r'''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
r = Path(os.environ['FIXTURE_ROOT'])
args = sys.argv
dest = Path(args[args.index('-o')+1])
api = args[args.index('-o')-1].split('/')[-1]
if 'PUT' in args:
    if (r/'fail').exists():
        (r/'fail').unlink()
        sys.exit(22)
    data = json.loads(Path(args[args.index('--data-binary')+1][1:]).read_text())['payload']
    (r/'active').write_text(data)
    dest.write_text('{}')
elif api == 'rules':
    rules = []
    for line in (r/'active').read_text().splitlines()[1:]:
        raw = json.loads(line.split('- ',1)[1]).split(',')
        rules.append(dict(type={'MATCH':'Match','DOMAIN-SUFFIX':'DomainSuffix','DOMAIN':'Domain'}[raw[0]],
                          payload=raw[1] if len(raw)==3 else '',proxy=raw[-1]))
    dest.write_text(json.dumps({'rules':rules}))
elif api == 'proxies':
    dest.write_bytes((r/'graph').read_bytes())
elif api == 'configs':
    dest.write_text('{"mode":"rule"}')
else:
    sys.exit(9)
'''


@unittest.skipUnless(sys.platform.startswith('linux') and shutil.which('jq'), 'Linux + jq transaction fixture')
class Transactions(unittest.TestCase):
    def test_adapter(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            state = root / 'jffs/home-edge-bootstrap-state'
            live = root / 'tmp/ShellCrash/config.yaml'
            overlay = root / 'jffs/ShellCrash/yamls/rules.yaml'
            script = root / 'jffs/scripts/home-edge-secure-temp.sh'
            for path in (state / 'lifecycle', live.parent, overlay.parent, script.parent):
                path.mkdir(parents=True)
            shutil.copyfile(ROOT / 'scripts/home-edge-secure-temp.sh', script)
            (state / 'CONTROLLER_SECRET.local').write_text('fixture-only')
            (live.parent / 'shellcrash.pid').write_text('123')
            (root / 'graph').write_text(json.dumps({'proxies': graph()}))
            (root / 'curl').write_text(FAKE_HTTP)
            (root / 'curl').chmod(0o700)
            initial = 'rules:\n  - "MATCH,Manual"\n'
            live.write_text(initial)
            (root / 'active').write_text(initial)
            overlay.write_text('# unrelated\n')

            def execute(request, error=None):
                body = adapter.script(request).decode().replace('/tmp/', d + '/tmp/').replace('/jffs/', d + '/jffs/')
                body = re.sub(r'core=/proc/.*?^}', 'core=/bin/true\nidentity() { return 0; }', body, count=1, flags=re.M | re.S)
                proc = subprocess.run(['sh', '-s'], input=body, capture_output=True, text=True, timeout=30,
                                      env=dict(os.environ, PATH=d + ':' + os.environ['PATH'], FIXTURE_ROOT=d))
                self.assertNotIn('fixture-only', proc.stdout + proc.stderr)
                self.assertFalse(list((root / 'tmp').glob('home-edge-*')))
                if error:
                    self.assertNotEqual(proc.returncode, 0)
                    self.assertIn(error, proc.stderr)
                else:
                    self.assertEqual(proc.returncode, 0, proc.stderr)
                return proc.stdout

            def inspect():
                snapshot = json.loads(execute(dict(action='inspect')))
                adapter.normalize(snapshot)
                return snapshot

            def proposal(data, edit):
                return dict(action='apply', snapshot_hash=data['snapshot_hash'], rules=adapter.changes(data, edit),
                            allow=[p for k in adapter.DOMAINS for p in adapter.profile(k)])

            one = proposal(inspect(), {'anthropic': 'Pool'})
            (root / 'fail').touch()
            execute(one, 'route_error=restored')
            self.assertEqual(live.read_text(), initial)
            self.assertEqual(overlay.read_text(), '# unrelated\n')
            self.assertEqual(execute(one).strip(), 'applied')
            execute(one, 'plan_changed')
            after = inspect()
            self.assertEqual(after['managed'], one['rules'])
            two = proposal(after, {'openai': 'SG [AI]'})
            execute(two)
            readback = inspect()
            self.assertEqual(readback['previous'], one['rules'])
            execute(dict(two, action='restore', snapshot_hash=readback['snapshot_hash'], rules=one['rules']))
            self.assertEqual(inspect()['managed'], one['rules'])
            execute(dict(one, snapshot_hash=inspect()['snapshot_hash'], rules=[]))
            self.assertEqual(overlay.read_text(), '# unrelated\n')
            self.assertEqual(live.read_text(), initial)
            execute(dict(one, snapshot_hash=inspect()['snapshot_hash']))
            self.assertTrue(overlay.read_text().endswith('# unrelated\n'))
            overlay.write_text('# owner changed\n' + overlay.read_text())
            execute(dict(action='inspect'), 'ownership_drift')


if __name__ == '__main__':
    unittest.main()
