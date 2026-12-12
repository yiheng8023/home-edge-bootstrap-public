"""Review official availability lists independently of route selection."""
import copy
import re
import urllib.request
from html.parser import HTMLParser

from route_policy import check

# The caller supplies this trusted list to the planner. A local catalog cannot
# add a download location or grant a new service routing capabilities.
SOURCES = {
    'openai': 'https://help.openai.com/en/articles/7947663-chatgpt-and-openai-api-supported-countries-and-territories',
    'anthropic': 'https://www.anthropic.com/legal/supported-regions',
    'gemini': 'https://support.google.com/gemini/answer/13575153?hl=en',
}

# Fixed English country names, not arbitrary page snippets or user-entered aliases.
NAMES = {
    'SG': 'Singapore', 'HK': 'Hong Kong', 'TW': 'Taiwan', 'JP': 'Japan', 'KR': 'South Korea',
    'US': 'United States', 'GB': 'United Kingdom', 'CA': 'Canada', 'AU': 'Australia',
    'NZ': 'New Zealand', 'FR': 'France', 'DE': 'Germany', 'NL': 'Netherlands',
    'IN': 'India', 'ID': 'Indonesia', 'MY': 'Malaysia', 'TH': 'Thailand', 'VN': 'Vietnam',
    'PH': 'Philippines', 'BR': 'Brazil', 'ES': 'Spain', 'IT': 'Italy', 'SE': 'Sweden',
    'CH': 'Switzerland', 'PL': 'Poland', 'AE': 'United Arab Emirates', 'ZA': 'South Africa',
    'CN': 'China',
}


class Rows(HTMLParser):
    def __init__(self):
        super().__init__()
        self.rows = []
        self.tags = []
        self.parts = []

    def finish_row(self):
        text = ' '.join(''.join(self.parts).split())
        if text:
            self.rows.append(text)
        self.parts.clear()

    def handle_starttag(self, tag, attrs):
        if tag in ('li', 'p', 'td'):
            self.finish_row()
            self.tags.append(tag)
        elif tag == 'br' and self.tags:
            self.finish_row()

    def handle_endtag(self, tag):
        if self.tags and tag == self.tags[-1]:
            self.tags.pop()
            self.finish_row()

    def handle_data(self, data):
        if self.tags:
            self.parts.append(data)


def extract(html):
    parser = Rows()
    parser.feed(html)
    rows = parser.rows
    check(rows.count('Albania') == rows.count('Zimbabwe') == 1, 'country list missing or ambiguous')
    countries = rows[rows.index('Albania'):rows.index('Zimbabwe') + 1]
    check(150 <= len(countries) <= 280 and len(set(countries)) == len(countries)
          and all(k in countries for k in ('Brazil', 'Canada', 'Germany', 'India', 'Mexico', 'Zambia'))
          and all(len(k) < 110 for k in countries), 'country list changed format')
    found = set(countries)
    # Ambiguous qualifications must not turn a previously listed region into
    # an apparent removal just because a publisher added explanatory text.
    for name in NAMES.values():
        if name not in found:
            check(not any(row.startswith((name + ' (', name + '*', name + ' [', name + ':'))
                          for row in countries), 'qualified region needs manual review')
    if 'United States of America' in found:
        found.add('United States')
    result = {code for code, name in NAMES.items() if name in found}
    check(len(result) >= 20, 'insufficient recognized region names')
    return result


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def fetch(key):
    request = urllib.request.Request(SOURCES[key], headers={
        'User-Agent': 'HomeEdgeBootstrap/1.0 (region availability check)', 'Accept-Language': 'en-US'})
    with urllib.request.build_opener(NoRedirect()).open(request, timeout=10) as response:
        check(response.status == 200 and response.geturl() == SOURCES[key]
              and response.headers.get_content_type() == 'text/html', 'unexpected source')
        raw = response.read(4000001)
        check(len(raw) <= 4000000, 'oversized source')
        return extract(raw.decode('utf-8'))


def refresh(catalog, key, today, read=fetch):
    result = copy.deepcopy(catalog)
    row = result['services'][key]
    supported = read(key)
    known = set(row['listed'] + row['unlisted'])
    check(known <= NAMES.keys() and supported <= NAMES.keys(), 'custom regions require manual review')
    row.update(reviewed=today.isoformat(), listed=sorted(known & supported), unlisted=sorted(known - supported))
    return result
