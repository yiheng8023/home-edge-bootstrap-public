"""SSH adapter. Only router-local tools see credentials and subscription data."""
import base64
import json
import re
import subprocess
from pathlib import Path

from route_policy import check, label

SCRIPT = Path(__file__).resolve().parents[1] / 'adapters/merlin/service-routes.sh'
# This narrow profile deliberately excludes shared Google/Cloudflare/WorkOS hosts.
DOMAINS = {
    'anthropic': ['claude.ai', 'anthropic.com', 'claude.com', 'claudeusercontent.com'],
    'openai': ['chatgpt.com', 'openai.com', 'oaistatic.com', 'oaiusercontent.com', 'oaistatsig.com'],
    'gemini': ['gemini.google.com', 'geminiweb-pa.clients6.google.com', 'gemini.gstatic.com',
               'bard.google.com', 'aistudio.google.com', 'generativelanguage.googleapis.com'],
}
EXAMPLES = {'anthropic': ['api.anthropic.com', 'platform.claude.com', 'assets.claude.ai',
                          'bridge.claudeusercontent.com'],
            'openai': ['auth.openai.com', 'api.openai.com']}


def profile(key):
    return [('DOMAIN,' if key == 'gemini' else 'DOMAIN-SUFFIX,') + d for d in DOMAINS[key]]


def script(request):
    encoded = base64.b64encode(json.dumps(request, ensure_ascii=False).encode()).decode()
    return SCRIPT.read_text(encoding='utf-8').replace('__REQUEST_B64__', encoded).encode()


def remote(target, request):
    check(re.fullmatch(r'[a-zA-Z0-9_][a-zA-Z0-9_.-]*@[a-zA-Z0-9][a-zA-Z0-9.-]*', target)
          and '..' not in target, 'invalid router')
    cmd = ['ssh', '-T', '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=6', '-o', 'StrictHostKeyChecking=yes',
           '-o', 'UpdateHostKeys=no', '--', target, 'sh -s']
    result = subprocess.run(cmd, input=script(request), capture_output=True, timeout=110)
    if result.returncode:
        errors = re.findall(rb'^route_error=([a-z_]+)', result.stderr, re.M)
        raise ValueError(', '.join(e.decode() for e in errors) or 'SSH or router prerequisites unavailable')
    check(len(result.stdout) <= 10 * 1024 * 1024, 'response too large')
    return result.stdout


def first_target(rules, host):
    for kind, pattern, target in rules:
        if kind in ('RuleSet', 'DomainRegex', 'GeoSite', 'DomainWildcard', 'AND', 'OR', 'NOT', 'SubRules'):
            return None  # opaque rule before the match
        if (kind == 'Match' or (kind == 'Domain' and pattern == host)
                or (kind == 'DomainSuffix' and (pattern == host or host.endswith('.' + pattern)))
                or (kind == 'DomainKeyword' and pattern in host)):
            return target
    return None


def validate_block(block):
    check(isinstance(block, list) and len(block) <= 32)
    rest = block[:]
    seen = set()
    while rest:
        domain, target = rest[0].rsplit(',', 1)
        keys = [k for k in DOMAINS if profile(k)[0] == domain]
        check(len(keys) == 1 and keys[0] not in seen and label(target), 'edited rule block')
        expected = [p + ',' + target for p in profile(keys[0])]
        check(rest[:len(expected)] == expected, 'incomplete rule block')
        rest = rest[len(expected):]
        seen.add(keys[0])


def watch_rows(rows):
    result = []
    for row in rows[:8] if isinstance(rows, list) else []:
        if not isinstance(row, dict) or not isinstance(row.get('dependencies'), list):
            continue
        fields = [row.get('name'), row.get('probe_state'), row.get('probe_reason'), *row['dependencies'][:3]]
        if all(isinstance(x, str) and re.fullmatch('[a-z][a-z0-9_-]{0,47}', x) for x in fields):
            result.append(fields)
    return result


def watch(target):
    payload = json.loads(remote(target, {'action': 'watch'}))
    rows = watch_rows(payload)
    check(rows and len(rows) == len(payload), 'watch_unverified')
    return rows


def normalize(data):
    check(re.fullmatch('[0-9a-f]{64}', data['snapshot_hash']), 'missing snapshot')
    validate_block(data['managed'])
    if data['previous'] is not None:
        validate_block(data['previous'])
    graph = {}
    for name, node in data['nodes'].items():
        kind = {'Selector': 'select', 'URLTest': 'pool', 'Fallback': 'pool'}.get(node['type'])
        if not kind:
            kind = 'other' if node.get('all') or node['type'] in (
                'Compatible', 'Reject', 'Direct', 'Pass', 'RejectDrop', 'PassRule', 'LoadBalance') else 'leaf'
        eligible = (kind in ('leaf', 'pool', 'select') and label(name) and
                    name not in ('GLOBAL', 'DIRECT', 'REJECT', 'PASS') and not name.startswith('Edge-'))
        graph[name] = dict(kind=kind, eligible=eligible, alive=node.get('alive') is True, now=node.get('now'),
                           members=node.get('all') or [], delay=node.get('delay', 0))
    failed = data.get('watch_failed') is True
    facts = dict(graph=graph, services={}, watch_failed=failed,
                 watch=[] if failed else watch_rows(data.get('watch')))
    stored = []
    for raw in data['overlay']:
        fields = raw.split(',', 2)
        if len(fields) == 3 and fields[0].upper() in ('DOMAIN', 'DOMAIN-SUFFIX'):
            kind = 'Domain' if fields[0].upper() == 'DOMAIN' else 'DomainSuffix'
            stored.append((kind, fields[1].strip().lower(), fields[2].strip()))
    for key, hosts in DOMAINS.items():
        checked = hosts + EXAMPLES.get(key, [])
        targets = [first_target(data['rules'], h) for h in checked]
        persistent = [first_target(stored, h) for h in checked]
        route = targets[0]
        if None in targets or any(t not in graph or not label(t) for t in targets):
            state = 'unresolved'
            route = None
        elif any(saved is not None and saved != live for saved, live in zip(persistent, targets)):
            state = 'drift'
        elif any(t.startswith('Edge-') for t in targets):
            state = 'managed_elsewhere'
        elif len(set(targets)) > 1:
            state = 'split'
        elif None in persistent:
            state = 'runtime_only'
        else:
            state = 'aligned'
        # A service can legitimately use different selectors for its UI and API.
        # Keep the first-match detail so the UI never presents one as the whole route.
        endpoints = {h: t for h, t in zip(checked, targets)
                     if t in graph and label(t)}
        facts['services'][key] = dict(route=route, state=state, endpoints=endpoints)
    return facts


def inspect(target):
    data = json.loads(remote(target, {'action': 'inspect'}))
    return data, normalize(data)


def changes(data, selected):
    # Preserve each unrelated service's complete block in its original order.
    entries = data['managed'][:]
    for key, target in selected.items():
        check(label(target) and target in data['nodes'], 'unavailable route')
        entries = [r for r in entries if r.rsplit(',', 1)[0] not in profile(key)]
        entries.extend(p + ',' + target for p in profile(key))
    validate_block(entries)
    return entries


def release(data, key):
    validate_block(data['managed'])
    return [r for r in data['managed'] if r.rsplit(',', 1)[0] not in profile(key)]


def commit(target, snapshot, entries, restore=False):
    validate_block(entries)
    check(not restore or entries == snapshot['previous'], 'rollback changed')
    check(all(r.rsplit(',', 1)[1] in snapshot['nodes'] for r in entries), 'route missing')
    answer = remote(target, {'action': 'restore' if restore else 'apply', 'snapshot_hash': snapshot['snapshot_hash'],
                             'rules': entries, 'allow': [p for k in DOMAINS for p in profile(k)]})
    check(answer.strip() in (b'applied', b'unchanged'), 'unconfirmed change')
    after, _ = inspect(target)
    check(after['managed'] == entries, 'readback failed')
