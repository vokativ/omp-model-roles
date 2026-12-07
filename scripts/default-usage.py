#!/usr/bin/env python3
"""default-usage.py - how often the `default` model role was really used, and why not.

Read-only analysis of OMP session logs (~/.omp/agent/sessions/<project>/<file>.jsonl).
Prints plain-text tables per calendar month (UTC) inside a window. Never writes any
file and never prints prompt text; only counts, model names, error classes and
project directory names.

Sections:
  1 main-session assistant turns by provider/model (totalTokens > 0), default share
  2 sessions that started on the default model: real default turns, first switch
    kind (from model_change events), seconds to first switch, first-switch targets
  3 error turns by provider and error class (402 / 403 / 429 highlighted), dates,
    and turns that ran on a fallback model after a fallback switch
  4 omp-recorded spend per provider/model (main + subagent files, deduped by response id)
  5 context size on default-model turns (p50/p90/max) and compaction events
  6 image attachments sent while the default model was active
  7 per-project session counts for sessions with real default turns

Main sessions are sessions/<proj>/<file>.jsonl (depth 2); deeper files are subagents
(counted for spend and errors only). Projects named -tmp* are skipped for session
statistics (they are throwaway probes) but still count for turns and spend.

Usage:
  python3 scripts/default-usage.py
  python3 scripts/default-usage.py --since 2026-11-03 --until 2026-12-08
  python3 scripts/default-usage.py --default mistral/zai-glm-5-3 --json > raw.json
  OMP_SESSIONS=/path/to/sessions python3 scripts/default-usage.py
  ssh <host> 'python3 - --since 2026-12-01' < scripts/default-usage.py

Options:
  --sessions DIR   sessions root (default $OMP_SESSIONS or ~/.omp/agent/sessions)
  --since DATE     first UTC day, inclusive (default 2026-11-03)
  --until DATE     last UTC day, exclusive (default tomorrow UTC)
  --default MODEL  provider/model of the default role (default: `omp config get
                   modelRoles --json` .value.default if omp is on PATH, else
                   mistral/zai-glm-5-3). A trailing :thinking-level is ignored.
  --json           print the raw aggregate as JSON instead of tables

Python 3.9+, stdlib only.
"""
import argparse
import collections
import datetime
import glob
import json
import os
import re
import shutil
import socket
import subprocess
import sys

FALLBACK_DEFAULT = 'mistral/zai-glm-5-3'
LEVELS = ('off', 'minimal', 'low', 'medium', 'high', 'xhigh', 'max')
R = collections.defaultdict


def parse_args():
    ap = argparse.ArgumentParser(description='Read-only analysis of default-role usage in OMP session logs.')
    ap.add_argument('--sessions', default=os.environ.get('OMP_SESSIONS') or os.path.expanduser('~/.omp/agent/sessions'))
    ap.add_argument('--since', default='2026-11-03')
    ap.add_argument('--until', default=None)
    ap.add_argument('--default', dest='default', default=None)
    ap.add_argument('--json', action='store_true')
    a = ap.parse_args()
    if a.until is None:
        a.until = (datetime.datetime.now(datetime.timezone.utc).date() + datetime.timedelta(days=1)).isoformat()
    return a


def strip_level(m):
    if m and ':' in m and m.rsplit(':', 1)[1] in LEVELS:
        return m.rsplit(':', 1)[0]
    return m


def resolve_default(arg):
    if arg:
        return strip_level(arg)
    if shutil.which('omp'):
        try:
            r = subprocess.run(['omp', 'config', 'get', 'modelRoles', '--json'], capture_output=True, text=True, timeout=20)
            v = json.loads(r.stdout)['value']['default']
            if v:
                return strip_level(v)
        except Exception:
            pass
    return FALLBACK_DEFAULT


def ts_epoch(ts):
    return datetime.datetime.fromisoformat(ts.replace('Z', '+00:00')).timestamp()


def pct(a, q):
    if not a:
        return None
    a = sorted(a)
    return a[min(len(a) - 1, int(round(q * (len(a) - 1))))]


def err_class(msg):
    msg = msg or ''
    m = re.match(r'\s*(\d{3})\b', msg) or re.search(r'\((\d{3})\)', msg) or re.search(r'"code":\s*(\d{3})', msg)
    status = m.group(1) if m else ''
    m = re.search(r'type=([A-Za-z_]+)', msg)
    code = m.group(1) if m else ''
    if not code:
        ts = re.findall(r'"type":\s*"([A-Za-z_]+)"', msg)
        ts = [t for t in ts if t != 'error']
        code = ts[-1] if ts else ''
    if not code:
        m = re.search(r'\b[a-z]+(?:_[a-z]+)+\b', msg)
        code = m.group(0) if m else ''
    if not (status or code):
        code = re.sub(r'\s+', ' ', msg.strip())[:40] or 'unknown'
    return (status + ' ' + code).strip()


def collect(root, since, until, default):
    mainturns = R(lambda: R(int))      # month -> model -> n
    spend = R(lambda: R(float))        # (month, model) -> cost/n/main
    spend_n = R(int)
    errs = []
    ctx = R(list)                      # month -> [ctx] on default turns
    comp = []
    imgs = R(int)                      # (month, model, kind) -> n
    sess = []
    fallbacks = R(int)                 # (month, target) -> turns after fallback switch
    fb_events = R(int)                 # (month, from, to) -> n
    seen = set()
    nfiles = 0
    for p in sorted(glob.glob(os.path.join(root, '**', '*.jsonl'), recursive=True)):
        rel = os.path.relpath(p, root).split(os.sep)
        main = len(rel) == 2
        proj = rel[0]
        try:
            with open(p, encoding='utf-8', errors='replace') as f:
                lines = f.read().splitlines()
        except Exception:
            continue
        nfiles += 1
        cur = None
        first_model = first_ts = None
        switches = []
        rows = []
        sturn = R(int)
        default_turns = 0
        for l in lines:
            try:
                o = json.loads(l)
            except Exception:
                continue
            ts = o.get('timestamp') or ''
            t = o.get('type')
            day = ts[:10]
            if t == 'session':
                continue
            if day < since or day >= until:
                if t == 'model_change' and day < since and not (o.get('role') or '').startswith('subagent'):
                    cur = o.get('model')
                continue
            mon = ts[:7]
            if t == 'model_change':
                mdl = o.get('model')
                role = o.get('role')
                if role and role.startswith('subagent'):
                    continue
                if first_model is None:
                    first_model = mdl
                    first_ts = ts
                elif mdl != cur:
                    switches.append((ts, cur, mdl, role or 'initial'))
                if role == 'fallback':
                    fb = o.get('fallback') or {}
                    fb_events[(mon, fb.get('from') or cur or '?', mdl)] += 1
                cur = mdl
                rows.append(('M', ts, mdl, role or 'initial'))
            elif t == 'compaction' and main:
                comp.append(dict(ts=ts, model=cur, tokensBefore=o.get('tokensBefore')))
            elif t == 'custom_message' and o.get('customType') == 'image-attachment' and main:
                imgs[(mon, cur or '?', 'attach')] += 1
            elif t == 'message':
                m = o.get('message') or {}
                role = m.get('role')
                if role == 'assistant':
                    u = m.get('usage') or {}
                    prov, mod = m.get('provider'), m.get('model')
                    key = '%s/%s' % (prov, mod)
                    tot = u.get('totalTokens') or 0
                    iserr = m.get('stopReason') == 'error'
                    if tot > 0 or iserr:
                        k2 = (m.get('responseId') or o.get('id'), m.get('timestamp'))
                        if k2 in seen:
                            continue
                        seen.add(k2)
                        c = (u.get('cost') or {}).get('total') or 0
                        if tot > 0:
                            s = spend[(mon, key)]
                            s['cost'] += c
                            spend_n[(mon, key)] += 1
                            if main:
                                s['main'] += c
                        cx = (u.get('input') or 0) + (u.get('cacheRead') or 0) + (u.get('cacheWrite') or 0)
                        if main and tot > 0:
                            mainturns[mon][key] += 1
                            sturn[key] += 1
                            rows.append(('A', ts, key, cx))
                            if key == default:
                                default_turns += 1
                                ctx[mon].append(cx)
                        if iserr:
                            errs.append(dict(ts=ts, provider=prov, model=key, main=main,
                                             cls=err_class(m.get('errorMessage')), proj=proj))
                elif role == 'user' and main:
                    cont = m.get('content')
                    if isinstance(cont, list):
                        n = sum(1 for b in cont if isinstance(b, dict) and b.get('type') == 'image')
                        if n:
                            imgs[(mon, cur or '?', 'inline')] += n
                    rows.append(('U', ts, cur))
        if main and (first_model or sturn) and not proj.startswith('-tmp'):
            sess.append(dict(path=os.path.relpath(p, root), proj=proj, first=first_model, first_ts=first_ts,
                             mon=(first_ts or rows[0][1])[:7],
                             switches=switches, default_turns=default_turns, turns=dict(sturn)))
        if main:
            # turns that ran on a fallback target before the next model_change
            for i, r in enumerate(rows):
                if r[0] == 'M' and r[3] == 'fallback':
                    n = 0
                    j = i + 1
                    while j < len(rows) and rows[j][0] != 'M':
                        if rows[j][0] == 'A':
                            n += 1
                        j += 1
                    fallbacks[(r[1][:7], r[2])] += n
    return dict(files=nfiles, mainturns=mainturns, spend=spend, spend_n=spend_n, errs=errs, ctx=ctx,
                comp=comp, imgs=imgs, sess=sess, fallbacks=fallbacks, fb_events=fb_events)


def months(a, b):
    y, m = int(a[:4]), int(a[5:7])
    out = []
    while '%04d-%02d' % (y, m) <= b[:7]:
        out.append('%04d-%02d' % (y, m))
        m += 1
        if m == 13:
            y, m = y + 1, 1
    return out


def table(rows, head=None, indent='  '):
    if head:
        rows = [head] + rows
    if not rows:
        return
    w = [max(len(str(r[i])) for r in rows) for i in range(len(rows[0]))]
    for k, r in enumerate(rows):
        print(indent + '  '.join((str(c).ljust(w[i]) if i == 0 else str(c).rjust(w[i])) for i, c in enumerate(r)))
        if head and k == 0:
            print(indent + '  '.join('-' * x for x in w))


def report(d, args, default):
    since, until = args.since, args.until
    # month of a session is the month of its first in-window model_change
    ms = months(since, (datetime.date.fromisoformat(until) - datetime.timedelta(days=1)).isoformat())
    print('default-usage  host=%s  window=%s..%s (UTC, end exclusive)  default=%s' % (socket.gethostname(), since, until, default))
    print('sessions root: %s  (%d jsonl files)' % (args.sessions, d['files']))
    for mon in ms + ['TOTAL']:
        sel = (lambda k: True) if mon == 'TOTAL' else (lambda k, mon=mon: k == mon)
        print('\n' + '=' * 78)
        print('MONTH %s' % mon)
        print('=' * 78)
        # 1
        c = collections.Counter()
        for m_, v in d['mainturns'].items():
            if sel(m_):
                for k, n in v.items():
                    c[k] += n
        tot = sum(c.values())
        print('\n[1] main-session assistant turns by provider/model (totalTokens>0): %d' % tot)
        table([[k, n, '%.1f%%' % (100.0 * n / tot)] for k, n in c.most_common(15)] +
              ([['(%d more)' % (len(c) - 15), '', '']] if len(c) > 15 else []), ['model', 'turns', 'share'])
        dn = c.get(default, 0)
        print('  default %s: %d of %d turns = %.1f%%' % (default, dn, tot, 100.0 * dn / tot if tot else 0))
        # 2
        S = [s for s in d['sess'] if sel(s['mon'])]
        started = [s for s in S if s['first'] == default]
        real = [s for s in started if s['default_turns']]
        print('\n[2] main sessions %d; started on default: %d; with >=1 real default turn: %d' % (len(S), len(started), len(real)))
        kinds = collections.Counter()
        tgt = collections.Counter()
        lat = []
        for s in started:
            if not s['switches']:
                kinds['stayed'] += 1
                continue
            sw = s['switches'][0]
            kinds[sw[3]] += 1
            tgt[sw[2]] += 1
            lat.append(ts_epoch(sw[0]) - ts_epoch(s['first_ts']))
        print('  first-switch kind: %s' % (dict(kinds) or '-'))
        if lat:
            lat.sort()
            print('  seconds to first switch: median %.0f, within 30s %d of %d, min %.0f, max %.0f' %
                  (pct(lat, .5), sum(1 for x in lat if x <= 30), len(lat), lat[0], lat[-1]))
        for k, n in tgt.most_common(8):
            print('  first-switch target: %-45s %d' % (k, n))
        # 3
        E = [e for e in d['errs'] if sel(e['ts'][:7])]
        print('\n[3] error turns: %d' % len(E))
        ec = collections.Counter((e['provider'], e['cls'], 'main' if e['main'] else 'sub') for e in E)
        rows = []
        for (pv, cl, wh), n in sorted(ec.items(), key=lambda x: -x[1]):
            days = sorted(set(e['ts'][:10] for e in E if (e['provider'], e['cls'], 'main' if e['main'] else 'sub') == (pv, cl, wh)))
            mark = '*' if re.match(r'(402|403|429)\b', cl) or 'billing_vibe_budget_exhausted' in cl or 'api_key_scope_not_allowed' in cl else ''
            rows.append([mark + str(pv), cl, wh, n, days[0] + ('..' + days[-1] if days[-1] != days[0] else '') + ' (%dd)' % len(days)])
        table(rows, ['provider', 'class', 'where', 'turns', 'dates'])
        if rows:
            print('  (* = 402 billing_vibe_budget_exhausted / 403 api_key_scope_not_allowed / 429)')
        for pat in ('402', '403', '429'):
            n = sum(v for (pv, cl, wh), v in ec.items() if cl.startswith(pat))
            if n:
                dd = sorted(set(e['ts'][:10] for e in E if e['cls'].startswith(pat)))
                print('  HTTP %s: %d turns on %s' % (pat, n, ', '.join(dd)))
        fb = collections.Counter()
        for (m_, tg), n in d['fallbacks'].items():
            if sel(m_):
                fb[tg] += n
        fe = collections.Counter()
        for (m_, fr, to), n in d['fb_events'].items():
            if sel(m_):
                fe[(fr, to)] += n
        print('  fallback switches: %d; turns that ran on a fallback model afterwards: %d' % (sum(fe.values()), sum(fb.values())))
        for (fr, to), n in fe.most_common(8):
            print('    %s -> %s  x%d' % (fr, to, n))
        for tg, n in fb.most_common(8):
            print('    turns on %-45s %d' % (tg, n))
        # 4
        rows = []
        total = 0.0
        for (m_, k), v in sorted(d['spend'].items(), key=lambda x: -x[1]['cost']):
            if sel(m_):
                total += v['cost']
                rows.append([k, d['spend_n'][(m_, k)], '$%.2f' % v['cost'], '$%.2f' % v['main']])
        agg = R(lambda: [0, 0.0, 0.0])
        for r in rows:
            a_ = agg[r[0]]
            a_[0] += r[1]
            a_[1] += float(r[2][1:])
            a_[2] += float(r[3][1:])
        rows = [[k, v[0], '$%.2f' % v[1], '$%.2f' % v[2]] for k, v in sorted(agg.items(), key=lambda x: -x[1][1])]
        print('\n[4] omp-recorded spend (main + subagent, deduped): $%.2f' % total)
        table([r for r in rows if float(r[2][1:]) > 0 or r[1]][:15], ['model', 'calls', 'cost', 'of which main'])
        pv = R(float)
        for (m_, k), v in d['spend'].items():
            if sel(m_):
                pv[k.split('/')[0]] += v['cost']
        print('  per provider: ' + ', '.join('%s $%.2f' % (k, v) for k, v in sorted(pv.items(), key=lambda x: -x[1]) if v))
        # 5
        cx = []
        for m_, v in d['ctx'].items():
            if sel(m_):
                cx += v
        print('\n[5] context size (input+cacheRead+cacheWrite) on default-model turns: %d turns' % len(cx))
        if cx:
            print('  p50 %d  p90 %d  max %d  >150k: %d  >200k: %d' % (pct(cx, .5), pct(cx, .9), max(cx),
                  sum(1 for x in cx if x > 150000), sum(1 for x in cx if x > 200000)))
        C = [x for x in d['comp'] if sel(x['ts'][:7]) and x['tokensBefore']]
        cd = [x['tokensBefore'] for x in C if x['model'] == default]
        print('  compactions (main): %d; on default model: %d' % (len(C), len(cd)))
        if cd:
            print('  tokensBefore on default: p50 %d  p90 %d  max %d' % (pct(cd, .5), pct(cd, .9), max(cd)))
        ca = [x['tokensBefore'] for x in C]
        if ca:
            print('  tokensBefore all models: p50 %d  p90 %d  max %d' % (pct(ca, .5), pct(ca, .9), max(ca)))
        # 6
        im = collections.Counter()
        allim = 0
        for (m_, md, kd), n in d['imgs'].items():
            if sel(m_):
                allim += n
                if md == default:
                    im[kd] += n
        print('\n[6] image attachments while default model active: %d (attach %d, inline %d); all models: %d' %
              (sum(im.values()), im['attach'], im['inline'], allim))
        # 7
        pc = collections.Counter(s['proj'] for s in S if s['default_turns'])
        print('\n[7] sessions with real default turns by project: %d sessions, %d projects' % (sum(pc.values()), len(pc)))
        table([[k, n] for k, n in pc.most_common(30)], ['project', 'sessions'])


def jsonable(x):
    if isinstance(x, dict):
        return {('|'.join(map(str, k)) if isinstance(k, tuple) else str(k)): jsonable(v) for k, v in x.items()}
    if isinstance(x, (list, tuple)):
        return [jsonable(v) for v in x]
    return x


def main():
    args = parse_args()
    default = resolve_default(args.default)
    d = collect(args.sessions, args.since, args.until, default)
    if args.json:
        out = jsonable(d)
        out['meta'] = dict(host=socket.gethostname(), since=args.since, until=args.until, default=default)
        json.dump(out, sys.stdout, indent=1)
        print()
    else:
        report(d, args, default)


if __name__ == '__main__':
    main()
