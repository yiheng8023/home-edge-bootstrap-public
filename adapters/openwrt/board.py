"""Classify a local OpenWrt board export. No connection, discovery or installation."""
import json
import re
import sys


def fields(pairs):
    result = dict(pairs)
    if len(result) != len(pairs):
        raise ValueError('ambiguous board data')
    return result


def main():
    print('adapter=openwrt\nscope=board_export_only\napply_supported=false')
    try:
        if len(sys.argv) != 1 or sys.stdin.isatty():
            raise ValueError
        raw = sys.stdin.buffer.read(65537)
        if len(raw) > 65536:
            raise ValueError
        data = json.loads(raw.decode('utf-8-sig'), object_pairs_hook=fields)
        release = data['release']
        target, version = release['target'], release['version']
        if (release['distribution'] != 'OpenWrt'
                or not any(isinstance(data.get(k), str) and data[k].strip() for k in ('model', 'board_name'))
                or not re.fullmatch(r'[A-Za-z0-9_-]{1,48}/[A-Za-z0-9_-]{1,48}', target)
                or not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_.+-]{0,47}', version)):
            raise ValueError
    except (ValueError, TypeError, KeyError, OSError, RecursionError):
        print('board_state=unverified')
        return 2
    print(f'board_state=recognized\ntarget={target}\nversion={version}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
