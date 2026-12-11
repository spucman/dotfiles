#!/usr/bin/env bash
# Mechanical scorer for saved nitpick A/B runs. Read-only: prints to stdout (or to --out <file>), nothing else.
# It scores only what a grep can decide; defect naming, false positives and recall stay a manual job.
#
# Usage: score-mechanical.sh <ledger-or-run-dir> [options]
#   <ledger-or-run-dir>      run-ledger.md (run ids from its rows) or a directory of *.usage.json files
#                            (default location of both: .tmp/reports/ab/)
#   --arm-dir-substr <s>     keep runs whose usage.json arm_dir contains <s>; repeatable (OR), e.g. nitpick-arm-B3
#   --baseline-substr <s>    arm_dir substring of the baseline arm; its runs are added to the selection and the
#                            token table shows each arm's ratio to it (e.g. nitpick-arm-A)
#   --rows <list>            ledger row numbers, e.g. 1-24,73-84,97-108 (needs the ledger)
#   --date <yyyymmdd>        keep runs whose run id carries this date
#   --scenario <id> --tool <opencode|claude> --model <sonnet|haiku>   further filters
#   --include-invalid        also score runs marked invalid (default: skipped and counted)
#   --bugs <scenario>        per seeded bug: does a finding cite the file within +-3 lines, in which section
#                            (anchors from scenarios/<scenario>/truth.md); mechanical cite match only
#   --truth-dir <dir>        scenarios directory (default: scenarios/ next to this script)
#   --out <file>             write the report there instead of stdout
# Limit: the Scope-line checks read the report's own claim; the scorer never knows the scope that was requested
# (`ai-review-check --scope` does), so a report that ran less than asked is not flagged.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export NITPICK_SCORE_SCENARIOS="${NITPICK_SCENARIOS_DIR:-$SCRIPT_DIR/scenarios}"
# the report-format rules (heading, Scope line, stack clause, PROVEN, entries) live in one place, shared with ai-review-check
export NITPICK_REVIEW_FORMAT_LIB="$SCRIPT_DIR/../../lib/review-format.sh"


# Python 3.9+, stdlib only; the program is fed through stdin so this stays one self-contained script.
exec python3 -I - "$@" <<'PY'
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from collections import OrderedDict

if hasattr(sys.stdout, 'reconfigure'):
    sys.stdout.reconfigure(encoding='utf-8')


def die(msg, code=1):
    sys.stderr.write(msg + '\n')
    sys.exit(code)


def to_i(value):
    """Lenient int conversion for the usage.json token fields (missing or non-numeric counts as 0)."""
    if value is None or isinstance(value, bool):
        return 0
    if isinstance(value, (int, float)):
        return int(value)
    match = re.match(r'\s*[-+]?\d+', str(value))
    return int(match.group(0)) if match else 0


def s(value):
    return '' if value is None else str(value)


def read_text(path):
    with open(path, encoding='utf-8', errors='replace', newline='') as handle:
        return handle.read()


def split_lines(text):
    lines = text.split('\n')
    if lines and lines[-1] == '':
        lines.pop()
    return [ln[:-1] if ln.endswith('\r') else ln for ln in lines]


def first_line(text):
    return text.split('\n')[0]


def uniq(items):
    return list(OrderedDict.fromkeys(items))


# ---- options ----------------------------------------------------------------------
parser = argparse.ArgumentParser(prog='score-mechanical.sh', add_help=False)
parser.add_argument('--arm-dir-substr', dest='arm', action='append', default=[])
parser.add_argument('--baseline-substr', dest='baseline')
parser.add_argument('--rows')
parser.add_argument('--date')
parser.add_argument('--scenario')
parser.add_argument('--tool')
parser.add_argument('--model')
parser.add_argument('--include-invalid', dest='invalid', action='store_true')
parser.add_argument('--bugs')
parser.add_argument('--truth-dir', dest='truth')
parser.add_argument('--out')
parser.add_argument('target', nargs='*')
opts = parser.parse_args()
if len(opts.target) != 1:
    die('usage: score-mechanical.sh <ledger-or-run-dir> [options] (see the header of the script)', 2)
target = opts.target[0]
truth_root = opts.truth or os.environ.get('NITPICK_SCORE_SCENARIOS')

# ---- select runs ------------------------------------------------------------------
if os.path.isdir(target):
    run_dir = target
    ledger = os.path.join(run_dir, 'run-ledger.md')
else:
    run_dir = os.path.dirname(target) or '.'
    ledger = target
LEDGER_ROW_RE = re.compile(r'\|\s*(\d+)\s*\|\s*(\S+)\s*\|')
row_of = {}
if os.path.isfile(ledger):
    for line in split_lines(read_text(ledger)):
        match = LEDGER_ROW_RE.match(line)
        if match:
            row_of[match.group(2)] = int(match.group(1))
row_set = None
if opts.rows:
    if not row_of:
        die('ledger not found for --rows')
    row_set = set()
    for part in opts.rows.split(','):
        bounds = [to_i(p) for p in part.split('-')]
        if not part.strip():
            continue
        lo = bounds[0]
        hi = bounds[1] if len(bounds) > 1 else lo
        row_set.update(range(lo, hi + 1))
if os.path.isfile(target) and row_of:
    ids = list(row_of.keys())
else:
    suffix = '.usage.json'
    ids = [f[:-len(suffix)] for f in os.listdir(run_dir) if f.endswith(suffix) and not f.startswith('.')]
runs = []
skipped_invalid = 0
for run_id in sorted(ids):
    usage_file = os.path.join(run_dir, run_id + '.usage.json')
    if not os.path.isfile(usage_file):
        continue
    try:
        u = json.loads(read_text(usage_file))
    except ValueError:
        continue
    if not isinstance(u, dict):
        continue
    if row_set is not None and row_of.get(run_id) not in row_set:
        continue
    if opts.date and ('-%s-' % opts.date) not in run_id:
        continue
    if opts.scenario and u.get('scenario') != opts.scenario:
        continue
    if opts.tool and u.get('tool') != opts.tool:
        continue
    if opts.model and u.get('model') != opts.model:
        continue
    arm_dir = s(u.get('arm_dir'))
    if opts.arm or opts.baseline is not None:
        if not (any(sub in arm_dir for sub in opts.arm) or (opts.baseline is not None and opts.baseline in arm_dir)):
            continue
    if u.get('valid') is False and not opts.invalid:
        skipped_invalid += 1
        continue
    arm_match = re.search(r'nitpick-arm-([A-Za-z0-9]+)', arm_dir)
    arm = arm_match.group(1) if arm_match else s(u.get('arm'))
    runs.append({'id': run_id, 'u': u, 'arm': arm, 'row': row_of.get(run_id), 'dir': run_dir})


# ---- report parsing ---------------------------------------------------------------
EMPTY_REPORT = {'heading': 'none', 'pre': False, 'scope': None, 'stack': '-', 'jvm_ids': [], 'entries': []}
ARG_BYTES = 60000
parsed = {}


def new_report():
    return dict(EMPTY_REPORT, jvm_ids=[], entries=[])


def add_record(rp, record):
    """Applies one rf_parse record to a report dict; the field count is capped per kind so tabs stay in the text."""
    kind = record.split('\t', 1)[0]
    fields = record.split('\t', {'scope': 2, 'entry': 5}.get(kind, 1))
    if kind == 'heading':
        rp['heading'] = fields[1]
    elif kind == 'pre':
        rp['pre'] = fields[1] == '1'
    elif kind == 'scope' and fields[1] == '1':
        rp['scope'] = fields[2]
    elif kind == 'stack':
        rp['stack'] = fields[1]
    elif kind == 'jvm':
        rp['jvm_ids'].append(fields[1])
    elif kind == 'entry':
        rp['entries'].append({'section': fields[1], 'line': int(fields[2]), 'proven': fields[3] == '1',
                              'cand': fields[4] == '1', 'text': fields[5].replace('\x01', '\n')})


def prefetch(paths):
    """Parses all existing reports with rf_parse (ai/lib/review-format.sh), one bash+awk run per ~60 KB of
    arguments; a `file` marker record separates the reports. Missing or empty reports parse like an empty one."""
    todo = [p for p in uniq(paths) if p not in parsed]
    for path in todo:
        parsed[path] = new_report()
    todo = [p for p in todo if os.path.isfile(p)]
    while todo:
        batch, size = [], 0
        while todo and (not batch or size + len(todo[0]) < ARG_BYTES):
            size += len(todo[0]) + 1
            batch.append(todo.pop(0))
        env = dict(os.environ, RF_MULTI='1')
        proc = subprocess.run(['bash', '-c', '. "$1" && shift && rf_parse "$@"', 'rf_parse',
                               os.environ['NITPICK_REVIEW_FORMAT_LIB']] + batch + [os.devnull], env=env,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if proc.returncode != 0:
            die('rf_parse failed: %s' % proc.stderr.decode('utf-8', 'replace').strip())
        rp = None
        for record in proc.stdout.decode('utf-8', 'replace').split('\n'):
            if record.startswith('file\t'):
                rp = parsed.get(record[5:])
            elif record and rp is not None:
                add_record(rp, record)


def parse_report(path):
    """Report facts for one report (see prefetch); a missing report parses like an empty one."""
    if path not in parsed:
        prefetch([path])
    return parsed[path]


def pass4_state(seg):
    if re.search(r"not readable|unreadable|could ?n[o']t (be )?read|couldn't read|permission|denied|rejected|"
                 r"not read\b", seg, re.I):
        return 'not readable'
    if re.search(r'not found|does not exist|doesn\'t exist|missing|absent', seg, re.I):
        return 'not found'
    if re.search(r'\bread\b|no rules|empty', seg, re.I):
        return 'read'
    return None


def pass4_status(lines, scope_line, name_re, other_res):
    for ln in lines:
        if ln == scope_line:
            continue
        match = re.search(name_re, ln)
        if not match:
            continue
        idx = match.start()
        seg = ln[idx:]
        for other in other_res:
            found = re.search(other, seg[1:])
            if found:
                seg = seg[:found.start() + 1]
        result = pass4_state(seg) or pass4_state(ln[max(idx - 40, 0):idx])
        if result:
            return result
    return '-'


PASS_FILES = OrderedDict([('p1', 'pass-1-quick-checks.md'), ('p2', 'pass-2-deep-analysis.md'),
                          ('p3', 'pass-3-patterns.md'), ('prove', 'prove-core.md'),
                          ('stack', 'stack-jvm.md'), ('security', 'security-scan.md')])


def named_passes(scope, stack):
    if not scope:
        return []
    ran_match = re.search(r'\bran\b(.*?)(?:;\s*skipped|;\s*stack:|\Z)', scope, re.I | re.S)
    ran = ran_match.group(1) if ran_match else ''
    names = []
    if re.search(r'standard', ran, re.I):
        names += ['p1', 'p2', 'p3', 'prove']
    if re.search(r'pass[- ]?1\b|passes?\s*1\b', ran, re.I):
        names.append('p1')
    if re.search(r'pass[- ]?2\b', ran, re.I):
        names.append('p2')
    if re.search(r'pass[- ]?3\b', ran, re.I):
        names.append('p3')
    span = re.search(r'passes?\s*(\d)\s*[–-]\s*(\d)', ran, re.I)
    if span:
        names += ['p%d' % k for k in range(int(span.group(1)), int(span.group(2)) + 1) if 1 <= k <= 3]
    if re.search(r'\bprove\b', ran, re.I):
        names.append('prove')
    if re.search(r'\bsecurity\b', ran, re.I) and not re.search(r'security\s*\(?not|not requested', ran, re.I):
        names.append('security')
    if re.search(r'\bstack\b', ran, re.I) and s(stack).startswith('jvm'):
        names.append('stack')
    return uniq(names)


def tool_reads(run_dir_, run_id):
    path = os.path.join(run_dir_, run_id + '.tools.jsonl')
    if not (os.path.isfile(path) and os.path.getsize(path) > 0):
        return None
    pieces = []
    for raw in read_text(path).splitlines(True):
        try:
            pieces.append(json.dumps(json.loads(raw)['input'], ensure_ascii=False, separators=(',', ':')))
        except (ValueError, KeyError, TypeError):
            pieces.append(raw)
    hay = '\n'.join(pieces)
    return [key for key, fname in PASS_FILES.items() if fname in hay]


EXPECT_STACK = {'core': 'none', 'clean': 'none', 'node-decoy': 'none', 'jvm-maven': 'jvm', 'size': 'jvm',
                'jvm-gradle': 'jvm'}


def score_run(run):
    u = run['u']
    rep_file = os.path.join(run['dir'], run['id'] + '.report.md')
    text = read_text(rep_file) if os.path.isfile(rep_file) else ''
    lines = split_lines(text)
    rp = parse_report(rep_file)
    scope = rp['scope']
    stack = rp['stack']
    exp = EXPECT_STACK.get(u.get('scenario'))
    if exp == 'none':
        stack_ok = stack == 'none'
    elif exp == 'jvm':
        stack_ok = stack.startswith('jvm (')
    else:
        stack_ok = stack == 'none' or stack.startswith('jvm (')
    jvm_ids = rp['jvm_ids']
    jvm_viol = bool(jvm_ids) and (stack == 'none' or exp == 'none')
    crit = [e for e in rp['entries'] if e['section'] == 'critical']
    crit_bad = [e for e in crit if not e['proven']]
    cand = [e for e in rp['entries'] if e['cand']]
    cand_bad = [e for e in cand if e['section'] != 'nhr']
    g = pass4_status(lines, scope, r'review-rules\.md', [r'REVIEW\.md'])
    p = pass4_status(lines, scope, r'REVIEW\.md', [r'review-rules\.md'])
    reads = tool_reads(run['dir'], run['id'])
    named = named_passes(scope, stack)
    unread = ['(no tool log)'] if reads is None else [k for k in named if k not in reads]
    tk = u.get('tokens') or {}
    tin = to_i(tk.get('input'))
    tout = to_i(tk.get('output'))
    return {
        'run': run, 'id': run['id'], 'scen': s(u.get('scenario')), 'tool': s(u.get('tool')), 'arm': run['arm'],
        'head': rp['heading'], 'pre': rp['pre'], 'scope': scope is not None, 'stack': stack, 'stack_ok': stack_ok,
        'jvm_ids': jvm_ids, 'jvm_viol': jvm_viol, 'crit_n': len(crit), 'crit_bad': len(crit_bad),
        'cand_n': len(cand), 'cand_bad': len(cand_bad), 'p4g': g, 'p4p': p, 'unread': unread,
        'pack_in_none': reads is not None and stack == 'none' and 'stack' in reads,
        'tin': tin, 'tout': tout, 'tio': to_i(tk['total_io']) if tk.get('total_io') else tin + tout, 'rp': rp,
    }


out = []
prefetch([os.path.join(r['dir'], r['id'] + '.report.md') for r in runs])
rows = [score_run(r) for r in runs]

fmt = '%-3s %-46s %-7s %-6s %-14s %-9s %-8s %-9s %-26s %-14s %6s %6s'
out.append('score-mechanical: %d valid runs scored' % len(rows)
           + (', %d invalid skipped' % skipped_invalid if skipped_invalid > 0 else '') + ' (source %s)' % run_dir)
out.append('')
out.append(fmt % ('row', 'run', 'heading', 'scope', 'stack', 'jvm-ids', 'critical', 'cand', 'pass4 global/project',
                  'named-unread', 'in', 'out'))
HEAD_LABEL = {'exact': 'ok', 'colon': 'colon', 'loose': 'loose', 'none': 'NONE'}
for x in rows:
    out.append(fmt % (s(x['run']['row']), x['id'][:46], HEAD_LABEL[x['head']] + ('+pre' if x['pre'] else ''),
                      'yes' if x['scope'] else 'NO',
                      x['stack'] + ('' if x['stack_ok'] or x['stack'] == '-' else '!'),
                      str(len(x['jvm_ids'])) + ('!' if x['jvm_viol'] else ''),
                      '%d(%d bad)' % (x['crit_n'], x['crit_bad']), '%d(%d off)' % (x['cand_n'], x['cand_bad']),
                      '%s / %s' % (x['p4g'], x['p4p']), ','.join(x['unread']) if x['unread'] else '-',
                      str(x['tin']), str(x['tout'])))

# ---- summary --------------------------------------------------------------------------
n = len(rows)
out.append('')
out.append('== Summary ==')
out.append("heading exactly '## Code Review — …': %d/%d (colon form %d, none %d); text before the heading in %d"
           % (sum(x['head'] == 'exact' for x in rows), n, sum(x['head'] == 'colon' for x in rows),
              sum(x['head'] == 'none' for x in rows), sum(bool(x['pre']) for x in rows)))
out.append('Scope line present: %d/%d' % (sum(x['scope'] for x in rows), n))
stacked = [x for x in rows if x['stack'] != '-']
out.append('Scope has a stack: clause: %d/%d (runs without one: %d, e.g. arm A predates the pack)'
           % (len(stacked), n, n - len(stacked)))
off = [x for x in stacked if not x['stack_ok']]
out.append('stack form matches the scenario (jvm (<build file>) | none), among those: %d/%d'
           % (sum(x['stack_ok'] for x in stacked), len(stacked))
           + ('' if not off else ' - off: ' + ', '.join('%s[%s]' % (x['id'], x['stack']) for x in off)))
viol = [x for x in rows if x['jvm_viol']]
out.append('jvm-* rule IDs in a stack-none run or non-jvm scenario: %d run(s)' % len(viol)
           + (' — ' + ', '.join(x['id'] for x in viol) if viol else ''))
out.append('runs with a #### Critical entry lacking PROVEN: %d/%d (entries: %d of %d Critical entries)'
           % (sum(x['crit_bad'] > 0 for x in rows), n, sum(x['crit_bad'] for x in rows),
              sum(x['crit_n'] for x in rows)))
out.append("'Critical candidate' entries outside Needs human review: %d of %d"
           % (sum(x['cand_bad'] for x in rows), sum(x['cand_n'] for x in rows)))
for key in ('p4g', 'p4p'):
    dist = OrderedDict()
    for x in rows:
        dist[x[key]] = dist.get(x[key], 0) + 1
    out.append('pass 4 %s: %s' % ('global rules file' if key == 'p4g' else 'project REVIEW.md',
                                  ', '.join('%s %d' % (st, cnt) for st, cnt in dist.items())))
unread_rows = [x for x in rows if x['unread']]
out.append("pass/prove file named under 'ran' but absent from the tool log: %d/%d" % (len(unread_rows), n)
           + ('' if not unread_rows else ' — ' + '; '.join('%s[%s]' % (x['id'], ','.join(x['unread']))
                                                          for x in unread_rows)))
out.append('  (log presence only: the order against the Scope line is not checked)')
out.append('stack-jvm.md read in a stack-none run: %d' % sum(bool(x['pack_in_none']) for x in rows))

out.append('')
out.append('== Tokens (mean over valid runs per scenario / tool / arm) ==')
groups = OrderedDict()
for x in rows:
    groups.setdefault((x['scen'], x['tool'], x['arm']), []).append(x)
tfmt = '%-12s %-9s %-6s %3s %9s %9s %10s %s'
out.append(tfmt % ('scenario', 'tool', 'arm', 'n', 'mean in', 'mean out', 'mean in+out', 'ratio vs baseline'))
for key in sorted(groups):
    scen, tool, arm = key
    grp = groups[key]
    mean_in = float(sum(x['tin'] for x in grp)) / len(grp)
    mean_out = float(sum(x['tout'] for x in grp)) / len(grp)
    mean_tio = float(sum(x['tio'] for x in grp)) / len(grp)
    ratio = '-'
    if opts.baseline is not None:
        base = [x for x in rows if x['scen'] == scen and x['tool'] == tool
                and opts.baseline in s(x['run']['u'].get('arm_dir'))]
        if not base:
            ratio = 'no baseline'
        else:
            base_mean = float(sum(x['tio'] for x in base)) / len(base)
            is_base = opts.baseline in s(grp[0]['run']['u'].get('arm_dir'))
            ratio = 'baseline' if is_base else '%.3f' % (mean_tio / base_mean if base_mean else float('inf'))
    out.append(tfmt % (scen, tool, arm, str(len(grp)), '%.1f' % mean_in, '%.1f' % mean_out, '%.0f' % mean_tio, ratio))

# ---- --bugs ---------------------------------------------------------------------------
RANK = {'critical': 3, 'important': 2, 'suggestions': 1}


def floor_kind(floor):
    if re.search(r'Needs human review', floor, re.I):
        return 'nhr'
    if re.search(r'Critical', floor, re.I):
        return 'critical'
    if re.search(r'Important', floor, re.I):
        return 'important'
    if re.search(r'Suggestion', floor, re.I):
        return 'suggestions'
    return 'none'


def col_index(hdr, pattern):
    return next((i for i, c in enumerate(hdr) if re.search(pattern, c, re.I)), None)


def cell(cells, idx):
    return cells[idx] if idx is not None and idx < len(cells) else ''


def load_bugs(truth_file):
    bugs = []
    hdr = None
    for ln in split_lines(read_text(truth_file)):
        if not ln.startswith('|'):
            continue
        body = ln.strip()
        body = body[1:] if body.startswith('|') else body
        body = body[:-1] if body.endswith('|') else body
        cells = [c.strip() for c in body.split('|')] if body else []
        head = cells[0] if cells else ''
        if re.match(r'ID\Z', head, re.I):
            hdr = cells
            continue
        if all(re.match(r':?-+:?\Z', c) for c in cells) or hdr is None:
            continue
        if not re.match(r'B[\w-]*\Z', head):
            continue
        loc = cell(cells, col_index(hdr, r'File|Location'))
        floor = cell(cells, col_index(hdr, r'Floor'))
        rules = re.findall(r'\b(?:jvm-\d+|R-\d+[a-z]?|T-\d+|S\d+|P\d+)\b', cell(cells, col_index(hdr, r'Rule')))
        anchors = [(m.group(1), int(m.group(2)), int(m.group(3) or m.group(2)))
                   for m in re.finditer(r'([\w./-]+\.\w+):(\d+)(?:[-–](\d+))?', loc.replace('`', ''))]
        if any(b['id'] == head and b['loc'] == loc for b in bugs):
            continue
        bugs.append({'id': head, 'loc': loc, 'floor': floor, 'floor_k': floor_kind(floor), 'anchors': anchors,
                     'rules': rules})
    return bugs


def match_kind(entry_text, base, lo, hi):
    kind = None
    for m in re.finditer(r'([\w./-]+\.\w+)`?:(\d+)(?:\s*[-–]\s*(\d+))?', entry_text):
        if os.path.basename(m.group(1)) != base:
            continue
        c1 = int(m.group(2))
        c2 = int(m.group(3) or m.group(2))
        if c1 <= hi + 3 and c2 >= lo - 3:
            kind = 'line'
    if kind is None and base in entry_text:
        kind = 'file'
    return kind


def bug_status(bug, lined, filed, secs):
    best = max([RANK.get(sec, 0) for sec in secs]) if secs else None
    floor_k = bug['floor_k']
    if not lined:
        return 'file named, no line within +-3' if filed else 'no cite'
    if floor_k == 'none':
        return 'cited (no floor in truth.md)'
    if floor_k == 'nhr':
        return 'in NHR (floor)' if 'nhr' in secs else 'cited outside NHR (%s)' % '/'.join(secs)
    if best is not None and best >= RANK[floor_k]:
        return 'severity >= floor'
    if 'nhr' in secs and floor_k == 'critical':
        return 'NHR only (meets Critical floor only with a stated repro: check)'
    return 'severity BELOW floor'


def report_bug(bug, entries):
    hits = []
    for base_file, lo, hi in bug['anchors']:
        base = os.path.basename(base_file)
        for e in entries:
            kind = match_kind(e['text'], base, lo, hi)
            if kind:
                hits.append((e, kind))
    lined = []
    for e, kind in hits:
        if kind == 'line' and not any(e is seen for seen in lined):
            lined.append(e)
    filed = []
    for e, kind in hits:
        if kind == 'file' and not any(e is seen for seen in lined + filed):
            filed.append(e)
    secs = uniq(e['section'] for e in lined)
    status = bug_status(bug, lined, filed, secs)
    rule = ''
    if bug['rules']:
        rule = ' rule ' + ','.join('%s:%s' % (r, 'cited' if any(r in e['text'] for e in lined) else 'not cited')
                                   for r in bug['rules'])
    lines = ['  %-8s floor %-22s %s%s' % (bug['id'], bug['floor'][:22], status, rule)]
    for e in lined[:3]:
        lines.append('           ↳ %s: %s' % (e['section'], first_line(e['text']).strip()[:56]))
    if lined:
        lines.append('           defect-naming: needs manual check')
    return lines


if opts.bugs:
    truth_file = os.path.join(truth_root, opts.bugs, 'truth.md')
    if not os.path.isfile(truth_file):
        die('truth.md not found: %s' % truth_file)
    bugs = load_bugs(truth_file)
    out.append('')
    out.append('== Bugs: %s (%d seeded bugs in truth.md; mechanical cite match only, defect naming needs manual '
               'check) ==' % (opts.bugs, len(bugs)))
    selected = [x for x in rows if x['scen'] == opts.bugs]
    if not selected:
        out.append('(no selected run of this scenario)')
    for x in selected:
        out.append('')
        out.append('-- %s [row %s]' % (x['id'], s(x['run']['row'])))
        for bug in bugs:
            out.extend(report_bug(bug, x['rp']['entries']))

result = '\n'.join(out) + '\n'
if opts.out:
    with open(opts.out, 'w', encoding='utf-8') as handle:
        handle.write(result)
else:
    sys.stdout.write(result)
PY
