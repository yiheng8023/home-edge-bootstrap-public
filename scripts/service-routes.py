#!/usr/bin/env python3
"""Portable, on-demand service route review. No background process."""
import argparse
import datetime as dt
import json
import os
import subprocess
from pathlib import Path
import sys
import tempfile

import route_merlin as adapter
from route_policy import check, plan, validate
from route_profiles import EXPLICIT_ONLY, PROFILES
from route_regions import SOURCES, refresh

ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / 'config'
HOME = Path.home() / '.config' / 'home-edge-bootstrap'
PREFS = HOME / 'routes.json'
CACHE = HOME / 'regions.json'
SITE = CONFIG / 'site-routes.json'
TITLES = {key: spec.title for key, spec in PROFILES.items()}
REASONS = {
    'keep': ('按用户选择保留', 'Keep by request'),
    'already_aligned': ('已有分流符合偏好', 'Existing route matches'),
    'drift': ('重启后线路可能改变，请先核对启动合成结果，未接管', 'Routes may change on restart. Check the boot merge before changing'),
    'managed_elsewhere': ('已有独立服务组，保留其控制权', 'Existing service selector owns this route'),
    'unresolved': ('需先确认规则和实际出口', 'Check rule order and actual egress'),
    'stale': ('地区资料已过期或日期异常，请复核', 'Review expired or future-dated region data'),
    'no_verified_region': ('偏好地区未获当前资料支持', 'No listed preferred region'),
    'no_candidate': ('缺少可用的同地区线路，请检查订阅和成员', 'Check subscription and regional group membership'),
    'review': ('建议，需审查', 'Proposal for review'),
}
STATES = {'aligned': '规则一致', 'runtime_only': '未找到完整持久规则', 'split': '各域名走不同线路',
          'managed_elsewhere': '独立服务组', 'drift': '持久与运行规则不一致', 'unresolved': '无法确定'}
SUPPORT = {'listed': '已列出', 'unlisted': '未列出', 'unknown': '未知', 'stale': '待更新'}
WATCH_SIGNALS = {
    'frontend_available': ('识别到网页入口', 'Frontend detected'),
    'region_denied': ('明确拒绝当前地区', 'Region denied'),
    'transport_failed': ('未收到 HTTP 响应', 'No HTTP response'),
    'authentication_required': ('需要登录', 'Sign-in required'),
    'browser_challenge': ('需要浏览器验证', 'Browser challenge'),
    'rate_limited': ('请求受限', 'Rate limited'),
    'service_error': ('服务端错误', 'Server error'),
    'proxy_authentication_required': ('代理需要认证', 'Proxy authentication required'),
    'proxy_rate_limited': ('代理限流', 'Proxy rate limited'),
    'proxy_policy_denied': ('代理策略拒绝连接', 'Proxy policy denied connection'),
    'proxy_connect_rejected': ('代理未建立隧道', 'Proxy tunnel rejected'),
    'proxy_gateway_error': ('代理上游连接错误', 'Proxy gateway error'),
    'endpoint_responded': ('有 HTTP 响应', 'HTTP response received'),
    'request_transport_failed': ('未收到 HTTP 响应', 'No HTTP response'),
    'permission_or_policy_unknown': ('权限或策略未确认', 'Permission or policy unclear'),
    'unknown': ('无法确认', 'Unknown'),
}


def observation_text(state, reason, zh):
    if reason.startswith('proxy_') and reason in WATCH_SIGNALS:
        return WATCH_SIGNALS[reason][0 if zh else 1]
    key = state if state in ('frontend_available', 'region_denied', 'transport_failed') else reason
    return WATCH_SIGNALS.get(key, WATCH_SIGNALS['unknown'])[0 if zh else 1]


def prompt(message):
    if sys.stdin.isatty() or not hasattr(sys.stdin, 'buffer'):
        return input(message)
    # The parent menu needs the bytes following Back, including later confirmations.
    print(message, end='', flush=True)
    line = sys.stdin.buffer.raw.readline()
    if not line:
        raise EOFError
    return line.decode('utf-8').rstrip('\r\n')


def unique(pairs):
    d = dict(pairs)
    check(len(d) == len(pairs), 'duplicate field')
    return d


def load(path):
    check(path.is_file() and path.stat().st_size <= 131072, 'missing or large policy file')
    return json.loads(path.read_text(encoding='utf-8-sig'), object_pairs_hook=unique)


def save(path, obj):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    check(not path.is_symlink(), 'refusing symbolic link')
    with tempfile.NamedTemporaryFile('w', encoding='utf-8', dir=path.parent, delete=False) as out:
        tmp = Path(out.name)
        try:
            json.dump(obj, out, ensure_ascii=False, indent=2)
            out.write('\n')
            out.flush()
            os.fsync(out.fileno())
        except BaseException:
            out.close()
            tmp.unlink()
            raise
    try:
        os.replace(tmp, path)
    finally:
        if tmp.exists():
            tmp.unlink()


def settings(args):
    prefs_path = args.preferences or (PREFS if PREFS.exists() else SITE)
    prefs = load(prefs_path) if prefs_path.exists() or args.preferences else {
        'version': 1, 'services': {s: 'recommend' for s in SOURCES}}
    catalog = load(args.catalog or CONFIG / 'service-regions.json')
    validate(catalog, prefs, sources=SOURCES, explicit_only=EXPLICIT_ONLY)
    if not args.catalog and CACHE.exists():
        cached = load(CACHE)
        validate(cached, prefs, sources=SOURCES, explicit_only=EXPLICIT_ONLY)
        for key, item in cached['services'].items():
            if item['reviewed'] >= catalog['services'][key]['reviewed']:
                catalog['services'][key] = item
    validate(catalog, prefs, sources=SOURCES, explicit_only=EXPLICIT_ONLY)
    return catalog, prefs


def review_regions(args, catalog, interactive):
    failed = False
    for key, value in catalog['services'].items():
        print(TITLES[key], value['source'])
        try:
            new = refresh(catalog, key, dt.date.today())
        except (OSError, ValueError, UnicodeError):
            print('未能核实，保留原日期 / Source unavailable or unrecognized. Date unchanged.')
            failed = True
            continue
        listed = set(new['services'][key]['listed'])
        previous = set(value['listed'])
        print('+', sorted(listed - previous), '-', sorted(previous - listed),
              ' | ', value['reviewed'], '->', dt.date.today())
        if interactive and prompt('核对来源后输入 SAVE 保存到本机 / Check source, SAVE locally > ') == 'SAVE':
            check(settings(args)[0] == catalog, 'catalog changed')
            save(CACHE, new)
            catalog = new
            print(CACHE)
    if failed and not interactive:
        raise SystemExit(1)
    return not failed


def decisions_for(facts, catalog, prefs):
    return plan(catalog, prefs, facts, dt.date.today(), sources=SOURCES, explicit_only=EXPLICIT_ONLY)


def show(args, facts, catalog, prefs, *, inspect=False):
    decisions = decisions_for(facts, catalog, prefs)
    zh = args.lang == 'zh-CN'
    print('目标 / Target', args.router)
    print('偏好 / Preferences', args.preferences or (PREFS if PREFS.exists() else SITE if SITE.exists() else 'recommend'))
    for i, (key, item) in enumerate(decisions.items(), 1):
        code = item['state']
        text = STATES[code] if zh else code
        support = SUPPORT[item['support']] if zh else item['support']
        matches = facts['services'][key].get('matches') if inspect else None
        if matches and (PROFILES[key].shared or code in ('drift', 'unresolved', 'split')):
            heading = '持久覆盖 → 运行规则，? 表示未核实' if zh else 'Stored override → live rule, ? means unverified'
            print(f"{i}. {TITLES[key]}   {heading} [{item['region'] or '?'} / {support}]")
            for host, (stored, live) in matches.items():
                print(f"    {host}   {stored or '?'} → {live or '?'}")
        elif item['endpoints']:
            print(f"{i}. {TITLES[key]}   " + ('按域名分流' if zh else 'Per-domain routes'))
            for host, (target, area) in item['endpoints'].items():
                print(f"    {host} → {target} [{area or '?'}]")
        else:
            print(f"{i}. {TITLES[key]}   {item['current'] or '?'}   [{item['region'] or '?'} / {support}]")
        basis = item['reviewed'] or ('仅按明确偏好，未核实地区支持' if zh else
                                     'Explicit preference only, availability unverified')
        print('   ', text, '·', basis, '·', prefs['services'].get(key, 'keep'), '·',
              REASONS[item['reason']][0 if zh else 1])
        if item['target']:
            print('    →', item['target'], f"({item['target_region']})")
    if facts.get('watch_failed'):
        print('最近一次定时检查失败。按 8 重新检查。' if zh else
              'The last scheduled check failed. Press 8 to retry.')
    else:
        show_watch(facts.get('watch'), zh)
    print('地区来自名称和成员，仅供参考。域名规则和官方地区表不能证明账号或对话可用。'
          if zh else 'Region labels and rule matches are hints. They do not verify account access or generation.')
    return decisions


def show_watch(rows, zh):
    if rows:
        print('最近 30 分钟内的匿名检查 · 入口 / 依赖（只读）' if zh else
              'Anonymous checks within 30 minutes · entry / dependencies (read-only)')
        for name, state, reason, *deps in rows:
            signals = [observation_text(state, reason, zh), *(observation_text('', d, zh) for d in deps)]
            print('   ', TITLES.get(name, name), ' / '.join(signals))
    else:
        print('暂无近期业务检查结果，见 A → 8。' if zh else 'No recent service checks. See A → 8.')


def warn_shared(entries, zh):
    involved = {entry.split(',')[1] for entry in entries}
    hosts = sorted({h for p in PROFILES.values() for h in p.shared if h in involved})
    if hosts:
        print('共享接口，其他应用和设备访问这些域名也会受影响。' if zh else
              'Shared endpoints affect other apps and devices using these hosts.')
        print('   ', ', '.join(hosts))


def review(args, catalog, prefs, operation):
    snapshot, facts = adapter.inspect(args.router)
    results = show(args, facts, catalog, prefs, inspect=operation == 'status')
    if operation == 'status':
        return
    if operation == 'restore':
        entries = snapshot['previous']
        check(entries is not None, 'no previous managed rules')
        print('撤回上一轮分流变更 / Restore previous managed rules')
        print('当前 / Current', snapshot['managed'])
        print('恢复 / Restore', entries)
    elif operation == 'release':
        owned = {str(i): k for i, k in enumerate(results, 1)
                 if adapter.release(snapshot, k) != snapshot['managed']}
        if not owned:
            print('当前没有本工具的覆盖规则 / No managed overrides')
            return
        print('移除本工具的覆盖，恢复下层规则 / Remove override and use underlying rules')
        for index, key in owned.items():
            print(index, TITLES[key])
        choice = prompt('选择一个编号，空行取消 / Choose one, Enter cancels > ')
        if choice not in owned:
            return
        entries = adapter.release(snapshot, owned[choice])
        print('移除 / Remove', [r for r in snapshot['managed'] if r not in entries])
    else:
        eligible = {str(n): key for n, (key, item) in enumerate(results.items(), 1) if item['target']}
        if not eligible:
            print('无需改动或无可用建议 / Nothing to apply')
            return
        choice = prompt('选择要应用的服务编号，空行取消 / Select one service, Enter cancels > ')
        if choice not in eligible:
            return
        key = eligible[choice]
        item = results[key]
        entries = adapter.changes(snapshot, {key: item['target']})
        print(TITLES[key], '→', item['target'])
        for rule in adapter.profile(key):
            print('   ', rule)
    if entries == snapshot['managed']:
        print('unchanged')
        return
    warn_shared(set(entries) ^ set(snapshot['managed']), args.lang == 'zh-CN')
    print('仅更改上列分流，热加载并核验。失败尝试回退。菜单 6 可恢复上一版。'
          if args.lang == 'zh-CN' else 'Reload and verify the rules above. Attempt rollback on failure. Menu 6 restores one generation.')
    if prompt('输入 APPLY 确认，其他输入取消 / Type APPLY to confirm > ') != 'APPLY':
        return
    check(settings(args) == (catalog, prefs), 'settings changed')
    if operation != 'restore':
        check(decisions_for(facts, catalog, prefs) == results, 'plan expired')
    adapter.commit(args.router, snapshot, entries, operation == 'restore')
    print('应用并回读成功 / Applied and verified')


def customize(args, catalog, prefs):
    print('地区代码 / Regions', ' '.join(catalog['aliases']))
    updated = {'version': 1, 'services': {}}
    for key in TITLES:
        old = prefs['services'].get(key, 'keep')
        print(TITLES[key], old)
        if key in EXPLICIT_ONLY:
            answer = prompt('仅按明确偏好。回车保留，keep 不改，或按顺序填地区代码 / Enter, keep or codes (SG,JP) > ').strip()
        else:
            answer = prompt('保留 Enter，跟随原策略 keep，推荐 recommend，或按优先级填地区代码 / Enter, keep, recommend or codes (SG,JP) > ').strip()
        updated['services'][key] = (old if not answer else answer if answer in ('keep', 'recommend')
                                   else [x.strip().upper() for x in answer.split(',')])
    validate(catalog, updated, sources=SOURCES, explicit_only=EXPLICIT_ONLY)
    print(PREFS, updated['services'])
    if prompt('只保存偏好到本机 / SAVE preferences locally > ') == 'SAVE':
        check(settings(args) == (catalog, prefs), 'settings changed')
        save(PREFS, updated)
        return True
    return False


def client_check(zh):
    print('用已登录的客户端分别发一条无敏感内容的消息，收到完整回复后才选 Y。结果仅在本次终端显示。'
          if zh else 'Send a harmless message in each signed-in client. Mark Y only after a full reply. Terminal only.')
    path = prompt('1. 网关  2. 独立代理  3. 未知  0. 取消 > ' if zh else
                  '1. Gateway  2. Independent proxy  3. Unknown  0. Cancel > ').strip()
    if path in ('', '0'):
        return None
    check(path in ('1', '2', '3'), 'invalid path')
    result = {}
    for key, title in TITLES.items():
        answer = prompt(title + (' [Y 成功 / N 失败 / 回车跳过] > ' if zh else
                                 ' [Y pass / N fail / Enter skip] > ')).strip().lower()
        check(answer in ('y', 'n', ''), 'invalid result')
        result[key] = {'y': 'pass', 'n': 'fail', '': 'skipped'}[answer]
    print('client_report=manual', 'path=' + {'1': 'gateway', '2': 'independent', '3': 'unknown'}[path],
          *(f'{k}={v}' for k, v in result.items()))
    if 'fail' in result.values():
        print('用 4 核对路由，再用 8 对照匿名检查。' if zh else
              'Compare routes with 4 and anonymous checks with 8.')
        return 1
    return 0 if 'pass' in result.values() else None


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--router', help='SSH user@router')
    ap.add_argument('--lang', choices=['zh-CN', 'en'], default='en')
    ap.add_argument('--preferences', type=Path)
    ap.add_argument('--catalog', type=Path)
    ap.add_argument('--menu-status', type=int, default=0, help=argparse.SUPPRESS)
    actions = ap.add_mutually_exclusive_group()
    actions.add_argument('--menu', action='store_true')
    actions.add_argument('--check-regions', action='store_true', help='compare official lists without saving')
    actions.add_argument('--review', action='store_true', help='preview a change and confirm interactively')
    actions.add_argument('--restore', action='store_true', help='review previous rules and confirm interactively')
    args = ap.parse_args()
    if args.check_regions:
        review_regions(args, settings(args)[0], False)
        return
    if not args.router and not args.menu:
        ap.error('--router is required')
    if not args.menu:
        review(args, *settings(args), 'restore' if args.restore else 'apply' if args.review else 'status')
        return
    if args.catalog or args.preferences:
        ap.error('Use --review with explicit files')
    status = args.menu_status
    while True:
        print(('\nAI 服务分流\n1. 智能推荐与应用\n2. 设置或迁移偏好\n3. 保留现有分流并返回\n'
               '4. 查看分流与最近的业务检查\n5. 复核官方地区资料（联网）\n6. 恢复上一版受管规则\n7. 移除单项服务覆盖\n8. 立即检查已配置的服务（匿名联网，不换线）\nC. 客户端收发验收（手动）\n0. 返回')
              if args.lang == 'zh-CN' else
              '\nAI service routing\n1. Review and apply recommendations\n2. Set portable preferences\n'
              '3. Keep current routes and return\n4. Inspect active routes and recent checks\n5. Review official regions (online)\n'
              '6. Restore previous managed rules\n7. Remove one service override\n8. Check configured services now (anonymous, no switching)\nC. Client exchange check (manual)\n0. Back')
        option = prompt('L. Language / 语言   H. Help / 帮助  > ').upper()
        if option in ('0', '3'):
            return status
        if option in ('L', 'LANGUAGE'):
            args.lang = 'en' if args.lang == 'zh-CN' else 'zh-CN'
            continue
        if option in ('?', 'H', 'HELP'):
            print(ROOT / 'docs' / ('zh-CN' if args.lang == 'zh-CN' else '') / 'SERVICE_ROUTING.md')
            print(PREFS, CACHE)
            continue
        if option == 'C':
            try:
                outcome = client_check(args.lang == 'zh-CN')
                if outcome is not None:
                    status = outcome
            except ValueError:
                print('输入无效，已取消。' if args.lang == 'zh-CN' else 'Invalid entry. Check cancelled.')
                status = 1
            continue
        if option not in ('1', '2', '4', '5', '6', '7', '8'):
            print('无效选择。' if args.lang == 'zh-CN' else 'Invalid selection.')
            continue
        try:
            if option == '8':
                if not args.router:
                    args.router = prompt('路由器 / Router SSH (user@host) > ')
                if args.router:
                    show_watch(adapter.watch(args.router), args.lang == 'zh-CN')
                    status = 0
                continue
            catalog, prefs = settings(args)
            if option == '2':
                if customize(args, catalog, prefs):
                    status = 0
            elif option == '5':
                status = 0 if review_regions(args, catalog, True) else 1
            elif option in ('1', '4', '6', '7'):
                if not args.router:
                    args.router = prompt('路由器 / Router SSH (user@host) > ')
                if args.router:
                    review(args, catalog, prefs, {'1': 'apply', '4': 'status', '6': 'restore', '7': 'release'}[option])
                    status = 0
        except (OSError, ValueError, KeyError, TypeError, AttributeError, subprocess.SubprocessError) as e:
            status = 1
            if option == '8' and str(e) == 'watch_not_configured':
                print('请先配置 service-watch.json，按 H 查看指南。' if args.lang == 'zh-CN'
                      else 'Configure service-watch.json first. Press H for the guide.')
            elif option == '8' and str(e) in ('watch_unavailable', 'watch_unverified'):
                print('未取得有效结果。请核对路由器时间、代理地址和检查工具版本。按 H 查看指南。'
                      if args.lang == 'zh-CN' else
                      'No valid result. Check the router clock, proxy address and helper version. Press H for the guide.')
            else:
                error(e)
            args.router = None


def error(exc):
    reason = str(exc) if type(exc) is ValueError else type(exc).__name__
    print('检查 SSH、项目安装和策略文件。写入中断时先用 4 核对状态。'
          ' / Check SSH, installation and policy files. Inspect before retrying a write.', reason, file=sys.stderr)


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (EOFError, KeyboardInterrupt):
        print('已中断，写入时请核对状态 / Interrupted. Verify any pending write.')
        sys.exit(130)
    except (OSError, ValueError, KeyError, TypeError, AttributeError, subprocess.SubprocessError) as exc:
        error(exc)
        sys.exit(1)
