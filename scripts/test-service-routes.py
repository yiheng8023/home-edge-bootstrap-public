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
from route_profiles import EXPLICIT_ONLY, PROFILES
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
        return policy.plan(self.catalog, self.prefs, adapter.normalize(self.data), TODAY + dt.timedelta(days=days),
                           sources=regions.SOURCES)[key]

    def test_watch_has_no_routing_authority(self):
        before = self.decision()
        entry = dict(name='openai', probe_state='region_denied', probe_reason='explicit_region_rejection',
                     dependencies=['endpoint_responded'])
        self.data['watch'] = [entry, dict(entry, name='\x1b]8;;bad'), dict(entry, dependencies=['https://private'])]
        facts = adapter.normalize(self.data)
        self.assertEqual(facts['watch'], [['openai', 'region_denied', 'explicit_region_rejection', 'endpoint_responded']])
        self.assertEqual(before, self.decision())

    def test_watch_menu_displays_the_same_run_without_controller_or_preferences(self):
        answers = mock.Mock(side_effect=['8', '0'])
        report = [dict(name='gemini', probe_state='unknown', probe_reason='authentication_required',
                       dependencies=['endpoint_responded'])]
        out = io.StringIO()
        with mock.patch.object(sys, 'argv', ['service-routes.py', '--menu', '--router', 'demo@router']), \
                mock.patch.object(adapter, 'remote', return_value=json.dumps(report).encode()) as ssh, \
                mock.patch.dict(CLI['main'].__globals__, prompt=answers,
                                settings=mock.Mock(side_effect=AssertionError('unexpected policy read'))), \
                contextlib.redirect_stdout(out):
            self.assertEqual(CLI['main'](), 0)
        ssh.assert_called_once_with('demo@router', {'action': 'watch'})
        self.assertIn('Sign-in required / HTTP response received', out.getvalue())
        self.assertEqual(CLI['observation_text']('unknown', 'proxy_authentication_required', False),
                         'Proxy authentication required')
        self.assertEqual(CLI['observation_text']('transport_failed', 'proxy_gateway_error', True),
                         '代理上游连接错误')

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

    def test_idle_failure_preserves_only_an_aligned_healthy_single_region_path(self):
        nodes = self.data['nodes']
        nodes['Singapore backup'] = dict(type='Http', alive=False)
        nodes['Pool']['all'].append('Singapore backup')
        # A new route still requires every candidate member to be available.
        self.assertEqual(self.decision()['target'], 'SG [AI]')
        self.data['overlay'] = [r + ',Pool' for r in adapter.profile('openai')]
        self.data['rules'] = [['DomainSuffix', h, 'Pool'] for h in PROFILES['openai'].hosts]
        self.assertEqual(self.decision()['reason'], 'already_aligned')
        self.prefs['services']['openai'] = ['JP', 'SG']
        self.assertEqual(self.decision()['target_region'], 'JP')
        nodes['🇯🇵 Tokyo']['alive'] = False
        self.assertEqual(self.decision()['reason'], 'already_aligned')
        nodes['Pool']['now'] = 'Singapore backup'
        self.assertEqual(self.decision()['target'], 'SG [AI]')
        nodes['Pool']['now'] = 'SG [AI]'
        nodes['Pool']['alive'] = False
        self.assertEqual(self.decision()['target'], 'SG [AI]')
        nodes['Pool']['alive'] = True
        for name in ('🇯🇵 Tokyo', 'unknown', 'Edge-SG', 'Pool'):
            nodes['Pool']['all'] = ['SG [AI]', name]
            self.assertEqual(self.decision()['target'], 'SG [AI]', name)

    def test_policy_accepts_another_service_only_from_its_host(self):
        source = 'https://example.org/regions'
        item = dict(self.catalog['services']['openai'], source=source)
        catalog = dict(self.catalog, services={'other': item})
        prefs = {'version': 1, 'services': {'other': ['SG']}}
        facts = {'services': {'other': dict(state='runtime_only', route='native')},
                 'graph': {'Edge-SG': dict(kind='leaf', alive=True, eligible=True),
                           'SG locked': dict(kind='leaf', alive=True, eligible=False, delay=1),
                           'SG unknown': dict(kind='leaf', alive=True, delay=1)}}
        decision = policy.plan(catalog, prefs, facts, TODAY, sources={'other': source})
        self.assertEqual(decision['other']['target'], 'Edge-SG')
        with self.assertRaises(ValueError):
            policy.plan(catalog, prefs, facts, TODAY, sources=regions.SOURCES)
        with self.assertRaises(ValueError):
            policy.validate(catalog, prefs, sources={'other': source + '/changed'})

    def test_protected_children_cannot_offer_indirect_control(self):
        self.data['nodes']['Edge-gemini'] = self.data['nodes'].pop('Pool')
        self.data['nodes']['SG pool'] = dict(type='URLTest', alive=True, now='Edge-gemini', all=['Edge-gemini'])
        self.assertEqual(self.decision()['target'], 'SG [AI]')

    def test_usage_data_is_not_a_region(self):
        aliases = self.catalog['aliases']
        for name in ('Traffic 200GB', 'Quota 5.5 GB', '剩余流量 10 GB'):
            self.assertIsNone(policy.region(name, aliases))
        self.assertEqual(policy.region('Singapore · 50 GB', aliases), 'SG')
        self.assertEqual(policy.region('GB 01 · 100 GB', aliases), 'GB')

    def test_invalid_data_and_page(self):
        policy.validate(CATALOG, self.prefs, sources=regions.SOURCES)
        for value in (['ZZ'], [], ['SG', 'SG'], 'auto'):
            self.prefs['services']['openai'] = value
            with self.assertRaises(ValueError):
                self.decision()
        with self.assertRaises(ValueError):
            CLI['unique']([('openai', 1), ('openai', 2)])
        names = ['Albania', 'Mexico', 'Zambia'] + list(regions.NAMES.values()) + [str(i) for i in range(130)] + ['Zimbabwe']
        html = ''.join('<li>' + n + '</li>' for n in names)
        self.assertEqual(regions.extract(html), set(regions.NAMES))
        for template in ('<tr><td>{}</td></tr>', '<li><p>{}</p></li>', '<p>{}</p>'):
            page = ''.join(template.format(n) for n in names)
            page = page.replace('Singapore', '<strong>Sing</strong>apore')
            self.assertEqual(regions.extract(page), set(regions.NAMES))
        self.assertEqual(regions.extract('<p>' + '<br/>'.join(names) + '</p>'), set(regions.NAMES))
        self.assertEqual(regions.extract('<table><tr><td><ul>' + html + '</ul></td></tr></table>'),
                         set(regions.NAMES))
        with self.assertRaises(ValueError):
            regions.extract(html.replace('Singapore', 'Singapore (special conditions)'))
        for invalid in ('<p>Sign in</p>', html * 2, html.replace('Zambia', ''), html[:100]):
            with self.assertRaises(ValueError):
                regions.extract(invalid)

    def test_client_receipt_is_local_and_never_controls_a_route(self):
        out = io.StringIO()
        with mock.patch.object(sys, 'argv', ['service-routes.py', '--menu']), \
                mock.patch.object(adapter, 'remote', side_effect=AssertionError('unexpected SSH')), \
                mock.patch.dict(CLI['main'].__globals__, prompt=mock.Mock(side_effect=['C','1','y','n','','y','0']),
                                settings=mock.Mock(side_effect=AssertionError('unexpected settings read')),
                                save=mock.Mock(side_effect=AssertionError('unexpected disk write'))), \
                contextlib.redirect_stdout(out):
            self.assertEqual(CLI['main'](), 1)
        self.assertIn('client_report=manual path=gateway', out.getvalue())
        self.assertIn('openai=pass anthropic=fail gemini=skipped antigravity=pass', out.getvalue())

    def test_client_boundaries_and_transport_example(self):
        self.assertEqual(set(PROFILES), regions.SOURCES.keys() | set(EXPLICIT_ONLY))
        self.assertTrue(set(EXPLICIT_ONLY).isdisjoint(regions.SOURCES))
        prefixes = [r for key in PROFILES for r in adapter.profile(key)]
        self.assertLessEqual(len(prefixes), 32)
        self.assertEqual(len(prefixes), len({r.split(',')[1] for r in prefixes}))
        for spec in PROFILES.values():
            self.assertTrue(set(spec.shared) <= set(spec.hosts))
        required = {'oauth2', 'www', 'daily-cloudcode-pa', 'cloudcode-pa', 'businessaicode',
                    'aicode', 'jetski-webchannel'}
        self.assertEqual(set(adapter.profile('antigravity')),
                         {'DOMAIN,' + h + '.googleapis.com' for h in required})
        self.assertEqual(len(adapter.profile('gemini')), 6)
        self.assertTrue(set(adapter.profile('gemini')).isdisjoint(adapter.profile('antigravity')))
        definition = CLI['load'](ROOT / 'config/service-watch.antigravity.example.json')
        hosts = [h for row in definition['services'] for h in [row['host'], *row['dependencies']]]
        self.assertCountEqual(hosts, PROFILES['antigravity'].hosts)
        self.assertTrue(all(len(r['dependencies']) <= 3 for r in definition['services']))
        self.assertLessEqual(len(hosts) * definition['timeout_sec'], 90)
        self.assertEqual(len(hosts), len(set(hosts)))

    def test_explicit_only_never_inherits_provider_policy(self):
        def decide():
            return policy.plan(self.catalog, self.prefs, adapter.normalize(self.data), TODAY,
                               sources=regions.SOURCES, explicit_only=EXPLICIT_ONLY)['antigravity']
        self.assertEqual(decide()['reason'], 'keep')
        for bad in ('recommend', 'auto', [], ['XX'], ['SG', 'SG']):
            self.prefs['services']['antigravity'] = bad
            with self.assertRaises(ValueError):
                decide()
        self.prefs['services']['antigravity'] = ['SG', 'JP']
        self.catalog['services']['gemini'].update(listed=['HK'], unlisted=['JP','SG'], reviewed='2020-01-01')
        item = decide()
        self.assertEqual((item['target'], item['support'], item['reviewed']), ('Pool', 'unknown', None))
        self.data['nodes']['SG [AI]']['alive'] = False
        self.assertEqual(decide()['target'], '🇯🇵 Tokyo')
        self.data['nodes']['🇯🇵 Tokyo']['alive'] = False
        self.assertEqual(decide()['reason'], 'no_candidate')
        with self.assertRaises(ValueError):
            policy.validate(self.catalog, self.prefs, sources=regions.SOURCES, explicit_only=('gemini',))

    def test_account_and_model_routes_preserve_unmanaged_inputs(self):
        self.prefs['services']['antigravity'] = ['SG']
        def decision():
            return CLI['decisions_for'](adapter.normalize(self.data), self.catalog, self.prefs)['antigravity']
        self.data['overlay'] = [r + ',Pool' for r in adapter.profile('antigravity')]
        self.data['rules'] = [['Domain', h, 'Pool'] for h in PROFILES['antigravity'].hosts] + self.data['rules']
        self.assertEqual(decision()['reason'], 'already_aligned')
        self.assertIsNone(decision()['target'])
        self.data['overlay'].insert(0, 'DOMAIN-SUFFIX,googleapis.com,Manual')
        self.assertEqual(decision()['reason'], 'drift')
        self.data['rules'].insert(0, ['RuleSet', 'provider', 'Pool'])
        self.assertEqual(decision()['reason'], 'unresolved')
        self.data['rules'].pop(0)
        self.data['overlay'] = []
        self.data['rules'][0][-1] = 'Manual'
        self.assertEqual(decision()['state'], 'split')
        self.assertEqual(decision()['endpoints']['oauth2.googleapis.com'], ('Manual', 'HK'))
        self.data['nodes']['Edge-protected'] = self.data['nodes']['Manual']
        self.data['rules'][0][-1] = 'Edge-protected'
        self.assertEqual(decision()['reason'], 'managed_elsewhere')

    def test_status_compares_stored_and_live_routes_even_if_unresolved(self):
        self.data['overlay'] = ['DOMAIN,oauth2.googleapis.com,Pool',
                                'DOMAIN,www.googleapis.com,unknown-marker']
        self.data['rules'] = [['Domain', 'oauth2.googleapis.com', 'Manual'], ['RuleSet', 'opaque', 'Pool']]
        args = SimpleNamespace(lang='en', router='demo@example.invalid', preferences=None)
        out = io.StringIO()
        with mock.patch.object(adapter, 'inspect', return_value=(self.data, adapter.normalize(self.data))), \
                mock.patch.object(adapter, 'commit') as commit, contextlib.redirect_stdout(out):
            CLI['review'](args, self.catalog, self.prefs, 'status')
            commit.assert_not_called()
        result = out.getvalue()
        self.assertIn('oauth2.googleapis.com   Pool → Manual', result)
        self.assertIn('www.googleapis.com   ? → ?', result)
        self.assertNotIn('unknown-marker', result)
        for host in PROFILES['antigravity'].hosts:
            self.assertIn(host, result)

    def test_shared_endpoints_review_and_cancel(self):
        self.prefs['services']['antigravity'] = ['SG']
        args = SimpleNamespace(lang='en', router='demo@example.invalid', preferences=None)
        out = io.StringIO()
        with mock.patch.object(adapter, 'inspect', return_value=(self.data, adapter.normalize(self.data))), \
                mock.patch.object(adapter, 'commit') as commit, contextlib.redirect_stdout(out), \
                mock.patch.dict(CLI['review'].__globals__, prompt=mock.Mock(side_effect=['4', 'cancel'])):
            CLI['review'](args, self.catalog, self.prefs, 'apply')
            commit.assert_not_called()
        self.assertIn('Shared endpoints affect other apps', out.getvalue())
        for host in PROFILES['antigravity'].hosts:
            self.assertIn('DOMAIN,' + host, out.getvalue())
        self.assertNotIn('DOMAIN-SUFFIX,googleapis.com', out.getvalue())

    def test_board_evidence_only(self):
        probe = ROOT / 'adapters/openwrt/board.py'
        release = dict(distribution='OpenWrt', version='24.10.1', target='mediatek/filogic')
        board = dict(model='Example', board_name='test', hostname='private-marker', release=release)
        for data, code in ((board, 0), (dict(board, release={}), 2), ({}, 2),
                           (dict(board, release=dict(release, distribution='Other')), 2)):
            proc = subprocess.run([sys.executable, '-B', str(probe)], input=json.dumps(data),
                                  capture_output=True, text=True, timeout=10)
            self.assertEqual(proc.returncode, code, proc.stderr)
            self.assertIn('apply_supported=false', proc.stdout)
            self.assertNotIn('private-marker', proc.stdout + proc.stderr)
            if not code:
                self.assertIn('target=mediatek/filogic', proc.stdout)
        self.assertFalse((probe.parent / 'bootstrap.sh').exists())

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

    def test_boot_rules_respect_endpoint_priority(self):
        for key, host in [('openai', 'api.openai.com'), ('anthropic', 'api.anthropic.com')]:
            base = [pattern + ',Manual' for pattern in adapter.profile(key)]
            override = 'DOMAIN,' + host + ',Pool'
            self.data['overlay'] = [override] + base
            self.assertEqual(self.decision(key)['reason'], 'drift')
            self.data['overlay'] = base + [override]
            self.assertEqual(self.decision(key)['state'], 'aligned')
            self.data['overlay'] = [p.replace('DOMAIN-SUFFIX,', 'DOMAIN,') for p in base]
            self.assertEqual(self.decision(key)['state'], 'runtime_only')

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
            # An invalid target fails locally, without starting SSH. Navigating
            # back through help or re-entering A must keep the failed status.
            proc = subprocess.run(command, input=b'A\n8\nbad target\nH\n0\nA\n0\n0\n',
                                  capture_output=True, timeout=30, cwd=ROOT.parent)
            self.assertIn(b'invalid router', proc.stderr + proc.stdout)
            self.assertEqual(proc.returncode, 1, proc.stdout[-400:])

    @unittest.skipUnless(shutil.which('jq'), 'jq required for merge fixtures')
    def test_missing_rule_and_empty_pool(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            for node, pattern, expected in [('A', 'A', True), ('B', 'A', False), ('A', 'B', False)]:
                base = {'proxies': [{'name': 'A'}, {'name': 'B'}], 'rules': ['DOMAIN,x.invalid,' + node],
                        'proxy-groups': [{'name': 'Pool', 'type': 'url-test', 'proxies': ['A']}]}
                argv = ['jq', '-n']
                for key, data in [('base', base), ('peer', base), ('subscription', {'proxies': [{'name': 'A'}]}),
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
                self.assertFalse([p for p in (root / 'tmp').glob('home-edge-*')
                                  if p.name != 'home-edge-service-health'])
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
                            allow=[p for k in PROFILES for p in adapter.profile(k)])

            # Observation must work even when there is no controller or deployed
            # rule set. An observer can only return the bounded public fields.
            observer = script.parent / 'home-edge-service-health.sh'
            watch = state / 'service-watch.json'
            watch.write_text('{}')
            live.unlink()
            (state / 'CONTROLLER_SECRET.local').unlink()
            def install_observer(age):
                import time
                result = dict(schema_version=1, observed_at=int(time.time()) - age, mode='observe',
                              account_verified=False, egress_bound=False,
                              services=[dict(name='gemini', probe_state='unknown', probe_reason='authentication_required',
                                             dependencies=[dict(reason='endpoint_responded', host='private.invalid')])])
                observer.write_text("#!/bin/sh\n[ \"$1\" = --watch ] || exit 1\necho '" + json.dumps(result) + "'\n")
                return result
            install_observer(0)
            observed = json.loads(execute(dict(action='watch')))
            self.assertEqual(observed, [dict(name='gemini', probe_state='unknown', probe_reason='authentication_required',
                                             dependencies=['endpoint_responded'])])
            install_observer(1805)
            execute(dict(action='watch'), 'watch_unverified')
            watch.unlink()
            execute(dict(action='watch'), 'watch_not_configured')
            live.write_text(initial)
            (state / 'CONTROLLER_SECRET.local').write_text('fixture-only')
            import hashlib
            cached = root / 'tmp/home-edge-service-health'
            cached.mkdir()
            watch.write_text('{}')
            digest = hashlib.sha256(watch.read_bytes()).hexdigest()
            (cached / 'watch.json').write_text(json.dumps(dict(install_observer(0), config_sha256=digest)))
            (cached / 'watch.failed').write_text('0' * 64 + '\n')
            self.assertEqual(inspect()['watch'], observed)
            (cached / 'watch.failed').write_text(digest + '\n')
            failed = inspect()
            self.assertTrue(failed['watch_failed'])
            self.assertEqual(failed['watch'], [])
            watch.unlink()
            overlay.write_text('  - "DOMAIN,api.openai.com,Pool" # owner\n'
                               "  - 'DOMAIN-SUFFIX,anthropic.com,Manual'\n"
                               '  - DOMAIN,other.example.org,Other\n')
            self.assertEqual(inspect()['overlay'], ['DOMAIN,api.openai.com,Pool',
                                                    'DOMAIN-SUFFIX,anthropic.com,Manual'])
            overlay.write_text('  - DOMAIN-SUFFIX,googleapis.com,Manual\n'
                               '  - DOMAIN,oauth2.googleapis.com,Pool\n'
                               '  - DOMAIN,daily-cloudcode-pa.googleapis.com,Pool\n'
                               '  - DOMAIN,play.googleapis.com,Other\n'
                               '  - DOMAIN,notopenai.com,Other\n')
            self.assertEqual(inspect()['overlay'], ['DOMAIN-SUFFIX,googleapis.com,Manual',
                                                    'DOMAIN,oauth2.googleapis.com,Pool',
                                                    'DOMAIN,daily-cloudcode-pa.googleapis.com,Pool'])
            overlay.write_text('# unrelated\n')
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
            prior = inspect()
            combined = proposal(prior, {'gemini': 'Manual', 'antigravity': 'Pool'})
            execute(combined)
            both = inspect()
            self.assertEqual(adapter.normalize(both)['services']['antigravity']['state'], 'aligned')
            self.assertEqual(both['managed'], combined['rules'])
            self.assertEqual(both['previous'], one['rules'])
            self.assertTrue(overlay.read_text().endswith('# unrelated\n'))
            execute(dict(combined, action='restore', snapshot_hash=both['snapshot_hash'], rules=one['rules']))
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
