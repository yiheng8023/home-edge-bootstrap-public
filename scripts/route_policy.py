"""Pure route planning. Hosts supply a normalized graph, observed policy and clock."""
import datetime as dt
import re
import unicodedata

MAX_AGE = 90


def check(condition, message='invalid input'):
    if not condition:
        raise ValueError(message)


def label(value):
    return (isinstance(value, str) and 0 < len(value) <= 160 and value == value.strip()
            and not any(unicodedata.category(c).startswith('C') or c in ',#\\":{}\'' for c in value))


def validate(catalog, prefs, *, sources, explicit_only=()):
    check(catalog.keys() == {'version', 'aliases', 'services'} and catalog['version'] == 1)
    aliases = catalog['aliases']
    check(0 < len(aliases) <= 250)
    owners = {}
    for code, names in aliases.items():
        check(re.fullmatch('[A-Z]{2}', code) and isinstance(names, list) and 0 < len(names) <= 24)
        check(all(label(n) for n in names))
        for word in [code] + names:
            check(owners.setdefault(word.casefold(), code) == code, 'ambiguous region alias')
    check(sources and catalog['services'].keys() == sources.keys())
    for service, data in catalog['services'].items():
        check(data.keys() == {'listed', 'unlisted', 'reviewed', 'source'} and data['source'] == sources[service])
        check(dt.date.fromisoformat(data['reviewed']).isoformat() == data['reviewed'])
        check(isinstance(data['listed'], list) and isinstance(data['unlisted'], list))
        codes = data['listed'] + data['unlisted']
        check(isinstance(codes, list) and len(codes) == len(set(codes)) and set(codes) <= aliases.keys())
    check(prefs.keys() == {'version', 'services'} and prefs['version'] == 1)
    check(set(explicit_only).isdisjoint(sources) and len(set(explicit_only)) == len(explicit_only))
    check(prefs['services'].keys() <= sources.keys() | set(explicit_only))
    for key, value in prefs['services'].items():
        check(value == 'keep' or (value == 'recommend' and key in sources) or
              (isinstance(value, list) and 0 < len(value) == len(set(value)) and set(value) <= aliases.keys()),
              'invalid service preference')


def region_patterns(aliases):
    # Longest match first prevents 印度尼西亚 from also matching 印度.
    flags = {''.join(chr(127397 + ord(c)) for c in code): code for code in aliases}
    words = {w.casefold(): code for code, labels in aliases.items() for w in [code] + labels}
    words.update(flags)
    for word in sorted(words, key=len, reverse=True):
        pattern = re.escape(word)
        if word.isascii():
            pattern = r'(?<![a-z])' + pattern + r'(?![a-z])'
        yield word, re.compile(pattern), words[word]


def match_region(name, patterns):
    # A subscription's quota (e.g. "100 GB") is not a country code.
    text = re.sub(r'\d+(?:[.,]\d+)?\s*[kmgt]i?b(?:ps)?(?![a-z])', ' ', name.casefold())
    hits = set()
    for word, pattern, code in patterns:
        if word not in text:
            continue
        text, n = pattern.subn(' ', text)
        if n:
            hits.add(code)
    return next(iter(hits)) if len(hits) == 1 else ('mixed' if hits else None)


def region(name, aliases):
    return match_region(name, region_patterns(aliases))


def inventory(graph, aliases):
    """Never infer a group's future exit from its current fastest child alone."""
    check(0 < len(graph) <= 10000, 'route inventory unavailable')
    patterns = tuple(region_patterns(aliases))
    hints = {name: match_region(name, patterns) for name in graph}
    memo = {}
    available = set()

    def visit(name, seen):
        if name in seen or len(seen) > 16 or name not in graph:
            return None
        if name in memo:
            return memo[name]
        node = graph[name]
        # An adapter must opt in every member, including nested selectors.
        if node.get('eligible') is not True:
            return None
        kind = node['kind']
        hint = hints[name]
        if kind == 'leaf':
            result = hint if hint != 'mixed' else None
        elif kind in ('select', 'pool') and node['members'] and node['now'] in node['members']:
            children = {visit(x, seen | {name}) for x in node['members']}
            one = next(iter(children)) if len(children) == 1 else None
            result = one if one and hint in (None, one) else None
        else:
            result = None
        # Distinguish a homogeneous group from a fully available new target.
        # An idle member's outage must not pin a healthy pool to a single leaf.
        if result and node['alive'] is True and (kind == 'leaf' or all(x in available for x in node['members'])):
            available.add(name)
        memo[name] = result
        return result

    def current(name, *, retain=False):
        if retain and not memo.get(name):
            return None
        seen = set()
        while name in graph and name not in seen and len(seen) <= 16:
            seen.add(name)
            n = graph[name]
            if retain and n['alive'] is not True:
                return None
            if n['kind'] == 'leaf':
                return hints[name] if n['alive'] is True and hints[name] != 'mixed' else None
            if n['kind'] not in ('pool', 'select') or n['now'] not in n['members']:
                break
            name = n['now']
        return None

    # Only ordinary, existing, single-region groups or leaves can be targets.
    choices = {n: visit(n, set()) for n in graph if label(n)}
    return {n: c for n, c in choices.items() if n in available}, current


def plan(catalog, prefs, facts, today, *, sources, explicit_only=()):
    validate(catalog, prefs, sources=sources, explicit_only=explicit_only)
    graph = facts['graph']
    choices, current = inventory(graph, catalog['aliases'])
    decisions = {}
    for key in (*catalog['services'], *explicit_only):
        policy = catalog['services'].get(key)
        observed = facts['services'][key]
        route = observed.get('route')
        endpoints = observed.get('endpoints', {})
        multiple = len(set(endpoints.values())) > 1
        area = None if multiple else current(route)
        desired = prefs['services'].get(key, 'keep')
        if policy is None:
            # This is a user constraint, never a provider availability claim.
            allowed = [] if desired == 'keep' else desired
            support, reviewed = 'unknown', None
        else:
            reviewed = policy['reviewed']
            fresh = 0 <= (today - dt.date.fromisoformat(reviewed)).days <= MAX_AGE
            listed = policy['listed'] if fresh else []
            support = ('stale' if not fresh else 'listed' if area in listed else
                       'unlisted' if area in policy['unlisted'] else 'unknown')
            requested = [] if desired == 'keep' else desired
            allowed = listed if desired == 'recommend' else [c for c in requested if c in listed]
        entry = decisions[key] = dict(current=None if multiple else route, region=area, target=None,
                                      endpoints={h: (t, current(t)) for h, t in endpoints.items()} if multiple else {},
                                      state=observed['state'], reviewed=reviewed, support=support)
        if observed['state'] in ('drift', 'unresolved'):
            entry['reason'] = observed['state']
        elif desired == 'keep':
            entry['reason'] = 'keep'
        elif observed['state'] == 'managed_elsewhere':
            entry['reason'] = observed['state']
        elif support == 'stale':
            entry['reason'] = 'stale'
        elif (observed['state'] == 'aligned' and area in allowed and current(route, retain=True) == area and
              (desired == 'recommend' or not set(allowed[:allowed.index(area)]).intersection(choices.values()))):
            entry['reason'] = 'already_aligned'
        else:
            # A proposal is never authorization to replace a user's manual selection.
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
