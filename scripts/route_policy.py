"""Pure route planning. Hosts supply a normalized graph, observed policy and clock."""
import datetime as dt
import re
import unicodedata

SOURCES = {
    'openai': 'https://help.openai.com/en/articles/7947663-chatgpt-and-openai-api-supported-countries-and-territories',
    'anthropic': 'https://www.anthropic.com/legal/supported-regions',
    'gemini': 'https://support.google.com/gemini/answer/13575153?hl=en',
}
MAX_AGE = 90


def check(condition, message='invalid input'):
    if not condition:
        raise ValueError(message)


def label(value):
    return (isinstance(value, str) and 0 < len(value) <= 160 and value == value.strip()
            and not any(unicodedata.category(c).startswith('C') or c in ',#\\":{}\'' for c in value))


def validate(catalog, prefs):
    check(catalog.keys() == {'version', 'aliases', 'services'} and catalog['version'] == 1)
    aliases = catalog['aliases']
    check(0 < len(aliases) <= 250)
    owners = {}
    for code, names in aliases.items():
        check(re.fullmatch('[A-Z]{2}', code) and isinstance(names, list) and 0 < len(names) <= 24)
        check(all(label(n) for n in names))
        for word in [code] + names:
            check(owners.setdefault(word.casefold(), code) == code, 'ambiguous region alias')
    check(catalog['services'].keys() == SOURCES.keys())
    for service, data in catalog['services'].items():
        check(data.keys() == {'listed', 'unlisted', 'reviewed', 'source'} and data['source'] == SOURCES[service])
        check(dt.date.fromisoformat(data['reviewed']).isoformat() == data['reviewed'])
        check(isinstance(data['listed'], list) and isinstance(data['unlisted'], list))
        codes = data['listed'] + data['unlisted']
        check(isinstance(codes, list) and len(codes) == len(set(codes)) and set(codes) <= aliases.keys())
    check(prefs.keys() == {'version', 'services'} and prefs['version'] == 1)
    check(prefs['services'].keys() <= SOURCES.keys())
    for value in prefs['services'].values():
        check(value in ('keep', 'recommend') or
              (isinstance(value, list) and 0 < len(value) == len(set(value)) and set(value) <= aliases.keys()),
              'invalid service preference')


def region(name, aliases):
    # Longest match first prevents 印度尼西亚 from also matching 印度.
    flags = {''.join(chr(127397 + ord(c)) for c in code): code for code in aliases}
    words = {w.casefold(): code for code, labels in aliases.items() for w in [code] + labels}
    words.update(flags)
    text = name.casefold()
    hits = set()
    for word in sorted(words, key=len, reverse=True):
        if word not in text:
            continue
        pattern = re.escape(word)
        if word.isascii():
            pattern = r'(?<![a-z])' + pattern + r'(?![a-z])'
        text, n = re.subn(pattern, ' ', text)
        if n:
            hits.add(words[word])
    return next(iter(hits)) if len(hits) == 1 else ('mixed' if hits else None)


def inventory(graph, aliases):
    """Never infer a group's future exit from its current fastest child alone."""
    check(0 < len(graph) <= 10000, 'route inventory unavailable')
    hints = {name: region(name, aliases) for name in graph}
    memo = {}

    def visit(name, seen):
        if name in seen or len(seen) > 16 or name not in graph:
            return None
        if name in memo:
            return memo[name]
        node = graph[name]
        kind = node['kind']
        hint = hints[name]
        if kind == 'leaf':
            result = hint if node['alive'] is True and hint != 'mixed' else None
        elif kind in ('select', 'pool') and node['members'] and node['now'] in node['members']:
            children = {visit(x, seen | {name}) for x in node['members']}
            one = next(iter(children)) if len(children) == 1 else None
            result = one if one and hint in (None, one) and node['alive'] is True else None
        else:
            result = None
        memo[name] = result
        return result

    def current(name):
        seen = set()
        while name in graph and name not in seen and len(seen) <= 16:
            seen.add(name)
            n = graph[name]
            if n['kind'] == 'leaf':
                return visit(name, set())
            if n['kind'] not in ('pool', 'select') or n['now'] not in n['members']:
                break
            name = n['now']
        return None

    # Only ordinary, existing, single-region groups or leaves can be targets.
    choices = {n: visit(n, set()) for n in graph if label(n) and
               n not in ('GLOBAL', 'DIRECT', 'REJECT', 'PASS') and not n.startswith('Edge-')}
    return {n: c for n, c in choices.items() if c}, current


def plan(catalog, prefs, facts, today):
    validate(catalog, prefs)
    graph = facts['graph']
    choices, current = inventory(graph, catalog['aliases'])
    decisions = {}
    for key, policy in catalog['services'].items():
        observed = facts['services'][key]
        route = observed.get('route')
        endpoints = observed.get('endpoints', {})
        multiple = len(set(endpoints.values())) > 1
        area = None if multiple else current(route)
        desired = prefs['services'].get(key, 'keep')
        age = (today - dt.date.fromisoformat(policy['reviewed'])).days
        fresh = 0 <= age <= MAX_AGE
        listed = policy['listed'] if fresh else []
        entry = decisions[key] = dict(current=None if multiple else route, region=area, target=None,
                                      endpoints={h: (t, current(t)) for h, t in endpoints.items()} if multiple else {},
                                      state=observed['state'], reviewed=policy['reviewed'],
                                      support=('stale' if not fresh else 'listed' if area in listed else
                                               'unlisted' if area in policy['unlisted'] else 'unknown'))
        if observed['state'] in ('drift', 'unresolved'):
            entry['reason'] = observed['state']
        elif desired == 'keep':
            entry['reason'] = 'keep'
        elif observed['state'] == 'managed_elsewhere':
            entry['reason'] = observed['state']
        elif not fresh:
            entry['reason'] = 'stale'
        elif (observed['state'] == 'aligned' and area in listed and choices.get(route) == area and
              (desired == 'recommend' or area == desired[0])):
            entry['reason'] = 'already_aligned'
        else:
            # A proposal is never authorization to replace a user's manual selection.
            allowed = listed if desired == 'recommend' else [c for c in desired if c in listed]
            available = [n for n, c in choices.items() if c in allowed]
            if not available:
                entry['reason'] = 'no_verified_region' if not allowed else 'no_candidate'
                continue

            def score(n):
                node = graph[n]
                priority = (0 if choices[n] == area else 1) if desired == 'recommend' else allowed.index(choices[n])
                return (priority, 0 if n == route else 1, node['kind'] == 'leaf', node.get('delay') or 999999, n)

            target = min(available, key=score)
            if target == route and observed['state'] == 'aligned':
                entry['reason'] = 'already_aligned'
            else:
                entry.update(reason='review', target=target, target_region=choices[target])
    return decisions
