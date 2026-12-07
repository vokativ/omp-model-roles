#!/usr/bin/env python3
"""role-fit-stats.py - which models actually served which OMP roles, and how well.

Read-only analysis of the omp stats DB (~/.omp/stats.db) joined to the session
transcripts (~/.omp/agent/sessions). Prints plain-text tables only: counts, shares,
model names, agent types, purposes. Never writes a file and never prints prompt text.
"Turn" = a messages row with purpose IS NULL (conversation / agent turn); a "side
channel" is a row with purpose set (find, title, job-widget, judge, ...). Cost is omp's
API-equivalent estimate (list price x tokens), not subscription quota or billing.

Sections:
  1 conversation turns by model x main/subagent, with API-equivalent cost
  2 subagent turns by agent type x model: share served by the primary at spawn vs a
    retry-fallback hop vs a 'temporary' model switch (joined to each subagent
    transcript by entry id); main-session turns by how the model was selected; each run
    counted once (transcripts copied by forked sessions are skipped, see 'fork copies')
    2c task workers switched mid-run (role=temporary): runs, targets, turns before the
    switch, API-equivalent cost of the Opus turns after it
  3 side channels by purpose x model
  4 per-model quality: tool-call error rate (all tools, edit, write; n<30 -> '-') and
    turn stop reasons with quota errors (402/403/429/usage-limit) split from the rest
  5 per-model latency: ttft and duration median/p90, median output tokens/s
  6 cost by month x provider (UTC months) and subagent share of cost per provider
  7 configured vs observed: modelRoles / retry.fallbackChains models never seen in the
    window, and observed models that no role or chain names

The agent type of a subagent comes from the session_init entry of its transcript
(<session>/<Name>.jsonl); transcripts that are missing or have none are counted as
'unmapped'. "Primary at spawn" is that entry's resolvedModel.

Usage:
  python3 scripts/role-fit-stats.py --since 2026-11-03
  python3 scripts/role-fit-stats.py --since 2026-11-03 --until 2026-12-08
  python3 scripts/role-fit-stats.py --since 2026-11-03 --split 2026-11-19,2026-12-01
  ssh <host> 'python3 - --since 2026-12-01' < scripts/role-fit-stats.py

Options:
  --since DATE     first UTC day, inclusive (default 2026-11-03)
  --until DATE     last UTC day, exclusive (default tomorrow UTC)
  --db PATH        stats database (default ~/.omp/stats.db). If missing, run
                   `omp stats --summary` once to create it.
  --sessions DIR   sessions root (default $OMP_SESSIONS or ~/.omp/agent/sessions)
  --split DATES    comma-separated UTC days that split section 2 into periods
                   (e.g. config-change days); default: one period

Python 3.9+, stdlib only.
"""
import argparse
import bisect
import collections
import datetime
import json
import os
import re
import statistics
import shutil
import socket
import sqlite3
import subprocess
import sys
import time
from pathlib import Path

LEVELS = ('off', 'minimal', 'low', 'medium', 'high', 'xhigh', 'max')
MIN_N = 30
OK_STOPS = ('stop', 'toolUse')
LAT_STOPS = ('toolUse', 'stop', 'length')
QUOTA_RE = re.compile(r'(?<!\d)(?:402|403|429)(?!\d)|usage_limit|capacity|rate_limit|billing|out of credits|quota', re.I)
RID_RE = re.compile(rb'"responseId":"([^"]*)"')
R = collections.defaultdict
SF, EID, PROV, MODEL, AG, PUR, STOP, ERR, TTFT, DUR, OUT, COST, TS = range(13)

SQL_MESSAGES = ('SELECT session_file, entry_id, provider, model, agent_type, purpose, stop_reason, error_message, '
                'ttft, duration, output_tokens, cost_total, timestamp FROM messages '
                'WHERE timestamp >= ? AND timestamp < ?')
SQL_TOOLS = ('SELECT provider || \'/\' || model, agent_type, COUNT(*), '
             'SUM(COALESCE(is_error, 0)), '
             'SUM(CASE WHEN tool_name = \'edit\' THEN 1 ELSE 0 END), '
             'SUM(CASE WHEN tool_name = \'edit\' THEN COALESCE(is_error, 0) ELSE 0 END), '
             'SUM(CASE WHEN tool_name = \'write\' THEN 1 ELSE 0 END), '
             'SUM(CASE WHEN tool_name = \'write\' THEN COALESCE(is_error, 0) ELSE 0 END) '
             'FROM tool_calls WHERE timestamp >= ? AND timestamp < ? GROUP BY 1, 2')


# ---------------------------------------------------------------- helpers

def parse_args():
    ap = argparse.ArgumentParser(description='Read-only role-fit statistics from the omp stats DB and session logs.')
    ap.add_argument('--since', default='2026-11-03')
    ap.add_argument('--until', default=None)
    ap.add_argument('--db', default=str(Path.home() / '.omp' / 'stats.db'))
    ap.add_argument('--sessions', default=os.environ.get('OMP_SESSIONS') or str(Path.home() / '.omp' / 'agent' / 'sessions'))
    ap.add_argument('--split', default='')
    a = ap.parse_args()
    if a.until is None:
        a.until = (datetime.datetime.now(datetime.timezone.utc).date() + datetime.timedelta(days=1)).isoformat()
    a.split = [s.strip() for s in a.split.split(',') if s.strip()]
    for d in [a.since, a.until] + a.split:
        datetime.date.fromisoformat(d)
    return a


def day_ms(d):
    return int(datetime.datetime.strptime(d, '%Y-%m-%d').replace(tzinfo=datetime.timezone.utc).timestamp() * 1000)


_DAYS = {}


def day_of(ts):
    k = ts // 86400000
    s = _DAYS.get(k)
    if s is None:
        s = _DAYS[k] = time.strftime('%Y-%m-%d', time.gmtime(k * 86400))
    return s


def strip_level(m):
    if m and ':' in m and m.rsplit(':', 1)[1] in LEVELS:
        return m.rsplit(':', 1)[0]
    return m


def pc(a, b):
    return '%.1f%%' % (100.0 * a / b) if b else '-'


def rate(e, n):
    return '%.1f%%' % (100.0 * e / n) if n >= MIN_N else '-'


def share(a, b):
    return '%d (%s)' % (a, pc(a, b)) if a else '0'


def pctile(a, q):
    return a[min(len(a) - 1, int(q * len(a)))] if a else None


def fmt(x):
    return '-' if x is None else '%d' % round(x)


def short(m):
    return m.split('/', 1)[1] if '/' in m else m


def table(rows, head=None, left=(0,), indent='  '):
    if not rows:
        print(indent + '(none)')
        return
    allr = ([head] if head else []) + rows
    w = [max(len(str(r[i])) for r in allr) for i in range(len(allr[0]))]
    for k, r in enumerate(allr):
        print(indent + '  '.join((str(c).ljust(w[i]) if i in left else str(c).rjust(w[i])) for i, c in enumerate(r)).rstrip())
        if head and k == 0:
            print(indent + '  '.join('-' * x for x in w))


def more(rows, limit, ncols):
    if len(rows) > limit:
        return rows[:limit] + [['(%d more)' % (len(rows) - limit)] + [''] * (ncols - 1)]
    return rows


def heading(s):
    print('\n' + s)


def norm_agent(a):
    return 'main' if a == 'main' else 'subagent'


# ---------------------------------------------------------------- transcripts

class Scan:
    __slots__ = ('init', 'states', 'fb', 'is_sub', 'ok', 'rid', 'sw')

    def __init__(self, is_sub):
        self.init = None     # {'agent', 'resolved', 'day'} from session_init (subagent files)
        self.states = {}     # entry id -> (role, resolvedModelIsFallback, after-first-temporary-switch) of the latest model_change
        self.fb = []         # UTC days of in-window fallback model_change events
        self.is_sub = is_sub
        self.ok = False      # transcript was readable
        self.rid = None      # responseId of the first assistant message that has one (identifies a run; forks copy files)
        self.sw = None       # first role=temporary model_change: (target model, assistant turns before it)


def resolve_path(sf, root):
    if os.path.isfile(sf):
        return sf
    s = sf.replace('\\', '/')
    for marker in ('/agent/sessions/', '/sessions/'):
        if marker in s:
            p = os.path.join(root, s.split(marker, 1)[1])
            if os.path.isfile(p):
                return p
    return None


def scan_file(path, wanted, is_sub, since, until):
    sc = Scan(is_sub)
    cur = None
    nasst = 0
    try:
        with open(path, 'rb') as f:
            for line in f:
                if line.startswith(b'{"type":"message","id":"'):
                    eid = line[24:line.index(b'"', 24)].decode('utf-8', 'replace')
                    if eid in wanted:
                        sc.states[eid] = cur
                    if is_sub and line.find(b'"message":{"role":"assistant"', 0, 400) >= 0:
                        nasst += 1
                        if sc.rid is None:
                            m = RID_RE.search(line)
                            if m:
                                sc.rid = m.group(1).decode('utf-8', 'replace')
                elif line.startswith(b'{"type":"model_change"'):
                    d = json.loads(line)
                    role = d.get('role')
                    if is_sub and role == 'temporary' and sc.sw is None:
                        sc.sw = (strip_level(d.get('model')) or '?', nasst)
                    cur = (role, bool(d.get('resolvedModelIsFallback')), sc.sw is not None)
                    if cur[1]:
                        day = (d.get('timestamp') or '')[:10]
                        if since <= day < until:
                            sc.fb.append(day)
                elif is_sub and sc.init is None and line.startswith(b'{"type":"session_init"'):
                    d = json.loads(line)
                    sc.init = {'agent': d.get('agent'), 'resolved': strip_level(d.get('resolvedModel')),
                               'day': (d.get('timestamp') or '')[:10]}
        sc.ok = True
    except (OSError, ValueError):
        pass
    return sc


def scan_all(rows, root, since, until):
    wanted = R(set)
    is_sub = {}
    for r in rows:
        if r[PUR] is None:
            wanted[r[SF]].add(r[EID])
            is_sub[r[SF]] = r[AG] != 'main'
    scans = {}
    for sf, ids in wanted.items():
        p = resolve_path(sf, root)
        scans[sf] = scan_file(p, ids, is_sub[sf], since, until) if p else Scan(is_sub[sf])
    return scans


def fork_copies(rows, scans):
    """Subagent transcripts copied by forked sessions: files sharing the first assistant responseId are one run.
    Keep the copy with the most turn rows (ties: earliest session dir); return the set of the others."""
    nrows = collections.Counter(r[SF] for r in rows if r[PUR] is None)
    groups = R(list)
    for sf, sc in scans.items():
        if sc.is_sub and sc.ok:
            groups[sc.rid or sf].append(sf)
    skip = set()
    for g in groups.values():
        if len(g) > 1:
            g.sort(key=lambda sf: (-nrows[sf], os.path.basename(os.path.dirname(sf)), sf))
            skip.update(g[1:])
    return skip


# ---------------------------------------------------------------- sections

def sec1(rows):
    heading('[1] conversation turns (purpose IS NULL) by model x main/subagent, API-equivalent cost')
    agg = R(lambda: [0, 0.0, 0, 0.0])
    tot = [0, 0]
    for r in rows:
        if r[PUR] is not None:
            continue
        a = agg[r[PROV] + '/' + r[MODEL]]
        i = 0 if r[AG] == 'main' else 2
        a[i] += 1
        a[i + 1] += r[COST]
        tot[i // 2] += 1
    out = []
    for m, a in sorted(agg.items(), key=lambda x: -(x[1][0] + x[1][2])):
        out.append([m, a[0], pc(a[0], tot[0]), '%.2f' % a[1], '%.3f' % (a[1] / a[0]) if a[0] else '-',
                    a[2], pc(a[2], tot[1]), '%.2f' % a[3], '%.3f' % (a[3] / a[2]) if a[2] else '-', '%.2f' % (a[1] + a[3])])
    head = ['model', 'main n', 'share', 'main $', '$/turn', 'sub n', 'share', 'sub $', '$/turn', 'total $']
    table(more(out, 30, len(head)), head)
    sm = sum(a[1] for a in agg.values())
    ss = sum(a[3] for a in agg.values())
    print('  total: main %d turns $%.2f, subagent %d turns $%.2f' % (tot[0], sm, tot[1], ss))


def classify_main(st):
    if st is None:
        return 'no-state'
    role, fb = st[0], st[1]
    if fb:
        return 'fallback'
    if role == 'temporary':
        return 'temporary'
    if role is None or role.startswith('subagent:'):
        return 'session-start'
    return 'role:' + role


def sec2(rows, scans, per, labels, skip):
    heading('[2] subagent turns by agent type x model (agent type from the transcript session_init)')
    print('  periods (UTC, end exclusive): ' + ', '.join(labels))
    print('  primary = model equals the file\'s resolvedModel at spawn; else fallback = served after a')
    print('  model_change flagged resolvedModelIsFallback; else temporary = after a role=temporary switch.')
    print('  each run counted once: transcripts copied by forked sessions (same first assistant responseId) are skipped.')
    cls = R(collections.Counter)
    mods = R(collections.Counter)
    files = R(set)
    unm_files, unm_turns = set(), 0
    mk = R(collections.Counter)
    mk_model = collections.Counter()
    no_tr = 0
    skipped_turns = 0
    for r in rows:
        if r[PUR] is not None:
            continue
        if r[SF] in skip:
            skipped_turns += 1
            continue
        sc = scans.get(r[SF])
        st = sc.states.get(r[EID]) if sc else None
        model = r[PROV] + '/' + r[MODEL]
        p = per(day_of(r[TS]))
        if r[AG] == 'main':
            k = classify_main(st)
            mk[p][k] += 1
            mk_model[(k, model)] += 1
            continue
        init = sc.init if sc else None
        if not init or not init.get('agent'):
            unm_files.add(r[SF])
            unm_turns += 1
            if not (sc and sc.ok):
                no_tr += 1
            continue
        key = (init['agent'], p)
        c = cls[key]
        c['turns'] += 1
        if init.get('resolved') and model == init['resolved']:
            c['primary'] += 1
        elif st and st[1]:
            c['fallback'] += 1
        elif st and st[0] == 'temporary':
            c['temporary'] += 1
        else:
            c['other'] += 1
        mods[key][short(model)] += 1
        files[key].add(r[SF])
    fbev = R(int)
    fbfiles = R(set)
    mainfb, mainfb_files = 0, 0
    for sf, sc in scans.items():
        if not sc.fb or sf in skip:
            continue
        if not sc.is_sub:
            mainfb += len(sc.fb)
            mainfb_files += 1
        elif sc.init and sc.init.get('agent'):
            for d in sc.fb:
                fbev[(sc.init['agent'], per(d))] += 1
                fbfiles[(sc.init['agent'], per(d))].add(sf)
    tot_by_agent = collections.Counter()
    for (a, p), c in cls.items():
        tot_by_agent[a] += c['turns']
    out = []
    for a, _ in tot_by_agent.most_common():
        for p in labels:
            c = cls.get((a, p))
            if not c:
                continue
            n = c['turns']
            top = ', '.join('%s %d' % (m, v) for m, v in mods[(a, p)].most_common(4))
            out.append([a, p, len(files[(a, p)]), n, share(c['primary'], n), share(c['fallback'], n),
                        share(c['temporary'], n), share(c['other'], n),
                        fbev.get((a, p), 0), len(fbfiles.get((a, p), ())), top])
    if unm_turns:
        out.append(['(unmapped)', 'all', len(unm_files), unm_turns, '-', '-', '-', '-', '-', '-', ''])
    head = ['agent type', 'period', 'files', 'turns', 'primary', 'fallback', 'temporary', 'other', 'fb events', 'fb files', 'models (turns)']
    table(out, head, left=(0, 1, 10))
    print('  unmapped subagent files: %d (%d turns; %d turns in files with no readable transcript)' % (len(unm_files), unm_turns, no_tr))
    print('  fork copies skipped: %d files (%d turns)' % (len(skip), skipped_turns))
    print('  fallback events in main-session files: %d (in %d files)' % (mainfb, mainfb_files))

    heading('[2b] main-session turns by how the model was chosen (latest model_change before the turn)')
    kinds = collections.Counter()
    for p in labels:
        kinds.update(mk[p].keys())
    totals = {p: sum(mk[p].values()) for p in labels}
    out = []
    for k, _ in sorted(((k, sum(mk[p][k] for p in labels)) for k in kinds), key=lambda x: -x[1]):
        out.append([k] + [share(mk[p][k], totals[p]) for p in labels])
    table(out, ['selection'] + labels)
    print('  session-start = role None / subagent:*; role:X = owner role cycle; temporary = temporary pick;')
    print('  fallback = retry hop; no-state = no preceding model_change found (transcript missing or entry not matched).')
    out = [[k, m, n] for (k, m), n in mk_model.most_common(15)]
    table(out, ['selection', 'model', 'turns'], left=(0, 1))


def sec2c(rows, scans, skip, since, until):
    heading('[2c] task workers switched mid-run (model_change role=temporary), unique runs started in the window')
    runs = [sf for sf, sc in scans.items()
            if sc.is_sub and sc.ok and sf not in skip and sc.init and sc.init.get('agent') == 'task'
            and since <= sc.init['day'] < until]
    sw = [sf for sf in runs if scans[sf].sw]
    if not runs:
        print('  no task runs started in the window')
        return
    print('  task runs: %d; switched: %s (first temporary model_change in the file)' % (len(runs), share(len(sw), len(runs))))
    if not sw:
        return
    tgt = collections.Counter(scans[sf].sw[0] for sf in sw)
    table([[m, n] for m, n in tgt.most_common()], ['switch target', 'runs'])
    pre = sorted(scans[sf].sw[1] for sf in sw)
    print('  assistant turns before the switch: median %s, p10 %s, p90 %s' % (fmt(statistics.median(pre)), fmt(pctile(pre, 0.1)), fmt(pctile(pre, 0.9))))
    runset, swset = set(runs), set(sw)
    post = R(lambda: [0, 0.0])
    spend = 0.0
    for r in rows:
        if r[PUR] is not None or r[SF] not in runset:
            continue
        spend += r[COST]
        if r[SF] in swset:
            st = scans[r[SF]].states.get(r[EID])
            if st and st[2]:
                a = post[r[PROV] + '/' + r[MODEL]]
                a[0] += 1
                a[1] += r[COST]
    out = [[m, a[0], '%.2f' % a[1]] for m, a in sorted(post.items(), key=lambda x: -x[1][1])]
    table(more(out, 10, 3), ['model served after the switch', 'turns', 'API-eq $'], left=(0,))
    opus = [a for m, a in post.items() if 'opus' in m]
    on, oc = sum(a[0] for a in opus), sum(a[1] for a in opus)
    print('  Opus after the switch: %d turns, $%.2f API-equivalent (%s of the $%.2f these %d task runs cost)' % (on, oc, pc(oc, spend), spend, len(runs)))
    print('  turns are DB rows (purpose IS NULL) whose latest model_change followed the first temporary switch;')
    print('  an Opus list price of 2.00x Sonnet makes half of that $ the premium [INFERENCE: from the stats.db effective rates].')


def sec3(rows):
    heading('[3] side channels (purpose IS NOT NULL) by purpose x model')
    by = R(lambda: R(lambda: [0, 0.0]))
    ag = R(lambda: [0, 0])
    for r in rows:
        if r[PUR] is None:
            continue
        a = by[r[PUR]][r[PROV] + '/' + r[MODEL]]
        a[0] += 1
        a[1] += r[COST]
        ag[r[PUR]][0 if r[AG] == 'main' else 1] += 1
    out = []
    for pu, ms in sorted(by.items(), key=lambda x: -sum(v[0] for v in x[1].values())):
        n = sum(v[0] for v in ms.values())
        ranked = sorted(ms.items(), key=lambda x: -x[1][0])
        for i, (m, v) in enumerate(ranked[:5]):
            out.append([pu if i == 0 else '', n if i == 0 else '', ('%d/%d' % tuple(ag[pu])) if i == 0 else '',
                        m, v[0], pc(v[0], n), '%.2f' % v[1]])
        if len(ranked) > 5:
            rest = ranked[5:]
            out.append(['', '', '', '(%d other models)' % len(rest), sum(v[0] for _, v in rest),
                        pc(sum(v[0] for _, v in rest), n), '%.2f' % sum(v[1] for _, v in rest)])
    table(out, ['purpose', 'n', 'main/sub', 'model', 'calls', 'share', '$'], left=(0, 3))
    tot = sum(sum(v[0] for v in ms.values()) for ms in by.values())
    print('  side-channel calls: %d; the owning omp role per purpose is not recorded [INFERENCE: purpose -> role]' % tot)


def sec4(rows, con, has_tools, lo, hi):
    heading('[4] per-model quality')
    if has_tools:
        print('\n  [4a] tool-call error rate (tool_calls.is_error; NULL = not an error); rates suppressed ("-") when n<%d' % MIN_N)
        out, omitted = [], 0
        for m, ag, n, e, en, ee, wn, we in sorted(con.execute(SQL_TOOLS, (lo, hi)).fetchall(), key=lambda x: (norm_agent(x[1]), -x[2])):
            if n < 10:
                omitted += 1
                continue
            out.append([norm_agent(ag), m, n, rate(e, n), en, rate(ee, en), wn, rate(we, wn)])
        table(out, ['agent', 'model', 'calls n', 'all err', 'edit n', 'edit err', 'write n', 'write err'], left=(0, 1))
        print('  %d (model, agent) pairs with <10 calls omitted' % omitted)
    else:
        print('  [4a] skipped: this stats DB has no tool_calls table')
    print('\n  [4b] conversation-turn stop reasons (models with >=%d turns); quota = 402/403/429/usage-limit/capacity' % MIN_N)
    st = R(collections.Counter)
    for r in rows:
        if r[PUR] is not None:
            continue
        c = st[(r[PROV] + '/' + r[MODEL], norm_agent(r[AG]))]
        c['n'] += 1
        s = r[STOP]
        if s in OK_STOPS:
            c['ok'] += 1
        elif s == 'length':
            c['length'] += 1
        elif s == 'aborted':
            c['aborted'] += 1
        elif s == 'error':
            c['quota' if QUOTA_RE.search(r[ERR] or '') else 'other_err'] += 1
        else:
            c['other'] += 1
    out, omitted = [], 0
    for (m, ag), c in sorted(st.items(), key=lambda x: (x[0][1], -x[1]['n'])):
        if c['n'] < MIN_N:
            omitted += 1
            continue
        out.append([ag, m, c['n'], c['ok'], c['length'], c['aborted'], c['quota'], c['other_err'],
                    '%.1f%%' % (100.0 * c['other_err'] / (c['n'] - c['quota'])) if c['n'] > c['quota'] else '-'])
    table(out, ['agent', 'model', 'turns', 'ok', 'length', 'aborted', 'quota err', 'other err', 'other err % (excl quota)'], left=(0, 1))
    print('  %d (model, agent) pairs with <%d turns omitted; aborted = user/parent cancel or timeout (not split)' % (omitted, MIN_N))


def sec5(rows):
    heading('[5] per-model latency, conversation turns with stop_reason toolUse/stop/length (ms; models with >=%d rows)' % MIN_N)
    g = R(lambda: ([], [], []))
    for r in rows:
        if r[PUR] is not None or r[STOP] not in LAT_STOPS or not r[DUR]:
            continue
        key = (r[PROV] + '/' + r[MODEL], norm_agent(r[AG]))
        t, d, tps = g[key]
        d.append(r[DUR])
        if r[TTFT]:
            t.append(r[TTFT])
        if r[OUT] >= 50 and r[DUR] - (r[TTFT] or 0) > 500:
            tps.append(r[OUT] / ((r[DUR] - (r[TTFT] or 0)) / 1000.0))
    out, omitted = [], 0
    for (m, ag), (t, d, tps) in sorted(g.items(), key=lambda x: -len(x[1][1])):
        if len(d) < MIN_N:
            omitted += 1
            continue
        t.sort()
        d.sort()
        tps.sort()
        out.append([m, ag, len(d), fmt(pctile(t, .5)), fmt(pctile(t, .9)), fmt(pctile(d, .5)), fmt(pctile(d, .9)),
                    fmt(pctile(tps, .5)), len(tps)])
    table(out, ['model', 'agent', 'n', 'ttft med', 'ttft p90', 'dur med', 'dur p90', 'out tok/s med', 'tok/s n'], left=(0, 1))
    print('  tok/s = output tokens / ((duration - ttft) s) over rows with >=50 output tokens and >0.5 s decode;')
    print('  ttft stats use rows with a recorded ttft; %d (model, agent) pairs with <%d rows omitted' % (omitted, MIN_N))


def sec6(rows):
    heading('[6] API-equivalent cost (all rows incl. side channels) by month x provider, UTC months')
    cost = R(lambda: R(float))
    cnt = R(int)
    ms = set()
    for r in rows:
        mon = day_of(r[TS])[:7]
        ms.add(mon)
        cost[r[PROV]][mon] += r[COST]
        cnt[r[PROV]] += 1
    ms = sorted(ms)
    prov = sorted(cost, key=lambda p: -sum(cost[p].values()))
    out = [[p] + ['%.2f' % cost[p][m] for m in ms] + ['%.2f' % sum(cost[p].values()), cnt[p]] for p in prov]
    out.append(['all'] + ['%.2f' % sum(cost[p][m] for p in prov) for m in ms] +
               ['%.2f' % sum(sum(cost[p].values()) for p in prov), sum(cnt.values())])
    table(out, ['provider'] + ms + ['total $', 'calls'])
    print('  month buckets are UTC and cover only the window; a local-time bucketing moves a few $ between months')
    heading('[6b] subagent share of cost per provider (window, all rows)')
    s = R(lambda: [0, 0.0, 0, 0.0])
    for r in rows:
        a = s[r[PROV]]
        i = 0 if r[AG] == 'main' else 2
        a[i] += 1
        a[i + 1] += r[COST]
    out = []
    for p in sorted(s, key=lambda p: -(s[p][1] + s[p][3])):
        a = s[p]
        out.append([p, a[0], '%.2f' % a[1], '%.4f' % (a[1] / a[0]) if a[0] else '-', a[2], '%.2f' % a[3],
                    '%.4f' % (a[3] / a[2]) if a[2] else '-', pc(a[3], a[1] + a[3])])
    table(out, ['provider', 'main n', 'main $', '$/req', 'sub n', 'sub $', '$/req', 'sub share of $'])
    print('  cost is omp\'s list-price estimate; it is not subscription quota (Claude Max, ChatGPT Plus, ...) or billing')


def load_cfg(key):
    if not shutil.which('omp'):
        return None, 'omp not on PATH'
    try:
        r = subprocess.run(['omp', 'config', 'get', key, '--json'], capture_output=True, text=True, timeout=30)
        v = json.loads(r.stdout).get('value')
    except Exception as e:  # subprocess or JSON failure: report, do not crash the other sections
        return None, '%s: %s' % (type(e).__name__, e)
    return (v, None) if isinstance(v, dict) else (None, 'unexpected value for ' + key)


def sec7(rows):
    heading('[7] configured vs observed (current omp config vs window usage)')
    roles, e1 = load_cfg('modelRoles')
    chains, e2 = load_cfg('retry.fallbackChains')
    if roles is None and chains is None:
        print('  skipped: %s / %s' % (e1, e2))
        return
    primary = R(list)     # model -> roles it is primary of
    fallback = R(list)    # model -> 'role#pos' chain positions
    keyed = set()         # models used only as a chain key
    wild = []
    for role, m in (roles or {}).items():
        if isinstance(m, str) and m:
            primary[strip_level(m)].append(role)
    for key, chain in (chains or {}).items():
        if '/' in key and key not in (roles or {}):
            if key.endswith('*'):
                wild.append(key[:-1])
            else:
                keyed.add(strip_level(key))
        for i, m in enumerate(chain if isinstance(chain, list) else [], 1):
            m = strip_level(m)
            if m.endswith('*'):
                wild.append(m[:-1])
            else:
                fallback[m].append('%s#%d' % (key if '/' not in key else short(key), i))
    obs = R(lambda: [0, 0, 0])   # model -> all calls, conv turns, subagent calls
    for r in rows:
        o = obs[r[PROV] + '/' + r[MODEL]]
        o[0] += 1
        if r[PUR] is None:
            o[1] += 1
        if r[AG] != 'main':
            o[2] += 1
    conf = set(primary) | set(fallback) | keyed
    out = []
    for m in sorted(conf, key=lambda m: (obs[m][0] if m in obs else 0, m)):
        o = obs.get(m, [0, 0, 0])
        out.append([m, o[0], o[1], 'NEVER SEEN' if o[0] == 0 else '', ','.join(primary.get(m, [])) or '-',
                    ' '.join(fallback.get(m, [])) or '-', 'chain key' if m in keyed else ''])
    print('  configured models (primary of roles, fallback chain positions), least-used first')
    table(out, ['model', 'calls', 'conv turns', 'flag', 'primary of', 'fallback at', 'note'], left=(0, 3, 4, 5, 6))
    unconf = [(m, o) for m, o in obs.items() if m not in conf and not any(m.startswith(w) for w in wild)]
    tot = sum(o[0] for o in obs.values())
    print('\n  observed models named by no role or chain: %d of %d calls (%s)' % (
        sum(o[0] for _, o in unconf), tot, pc(sum(o[0] for _, o in unconf), tot)))
    out = [[m, o[0], pc(o[0], tot), o[1], o[2]] for m, o in sorted(unconf, key=lambda x: -x[1][0])]
    table(more(out, 25, 5), ['model', 'calls', 'share', 'conv turns', 'sub calls'])
    print('  the config is the current one; usage before a config change names models it no longer lists.')
    print('  provider aliases (codex/*, xai/*) are web-search side channels and are listed as unconfigured.')


# ---------------------------------------------------------------- main

def main():
    args = parse_args()
    db = Path(args.db).expanduser()
    if not db.is_file():
        sys.exit('stats DB not found: %s\nCreate it by running `omp stats --summary` once (omp builds it from the '
                 'session logs), then re-run; or pass --db PATH.' % db)
    lo, hi = day_ms(args.since), day_ms(args.until)
    try:
        con = sqlite3.connect(db.resolve().as_uri() + '?mode=ro', uri=True)
        tables = {r[0] for r in con.execute("SELECT name FROM sqlite_master WHERE type = 'table'")}
        if 'messages' not in tables:
            sys.exit('%s has no messages table; run `omp stats --summary` once to populate it.' % db)
        rows = con.execute(SQL_MESSAGES, (lo, hi)).fetchall()
    except sqlite3.DatabaseError as e:
        sys.exit('cannot read %s: %s' % (db, e))
    print('role-fit-stats  host=%s  window=%s..%s (UTC, end exclusive)' % (socket.gethostname(), args.since, args.until))
    print('stats db: %s  (%d message rows in window)' % (db, len(rows)))
    print('sessions root: %s' % args.sessions)
    if not rows:
        print('no messages in the window')
        return
    cuts = sorted(d for d in args.split if args.since < d < args.until)
    bounds = [args.since] + cuts + [args.until]
    labels = ['%s..%s' % (bounds[i][5:], bounds[i + 1][5:]) for i in range(len(bounds) - 1)] if cuts else ['all']

    def per(day):
        return labels[bisect.bisect_right(cuts, day)]

    scans = scan_all(rows, args.sessions, args.since, args.until)
    sec1(rows)
    skip = fork_copies(rows, scans)
    sec2(rows, scans, per, labels, skip)
    sec2c(rows, scans, skip, args.since, args.until)
    sec3(rows)
    sec4(rows, con, 'tool_calls' in tables, lo, hi)
    sec5(rows)
    sec6(rows)
    sec7(rows)


if __name__ == '__main__':
    main()
