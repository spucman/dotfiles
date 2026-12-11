#!/usr/bin/env python3
"""Dev-only linter for the ai/ tree (agents, skills, docs, cross-tree sync). Python stdlib only; installers never use it.

Runs on python 3.9+ (macOS system python); no PyYAML: the frontmatter format is constrained and parsed by hand.

Usage: python3 ai/lib/lint-ai.py [--root <repo-root>] [--strict]
  --root    repo root holding ai/ (and optionally config/); default: the repo containing this script.
            Tests pass a scratch copy of ai/ here, so rules whose inputs are missing there SKIP.
  --strict  turns every WARN into FAIL.
Output: one `OK|WARN|FAIL|SKIP <rule> <detail>` line per finding. Exit 1 if any FAIL, 2 on usage errors.

Agent frontmatter uses a constrained format (ai/lib/gen_claude_agents.py depends on it):
  keys only description/mode/model/permissions; description as a folded `>` block;
  model `claude-agent/(opus|sonnet|haiku)#(low|medium|high|xhigh|max)`;
  every permissions entry ONE line: `  - { action: X, resource: "Y", effect: Z }` (X a known action or <server>_<tool>,
  Z allow|ask|deny).

Flipped to FAIL (no longer WARN): skill-r-ids (no `R-NN` in ai/skills), skill-evals-dir (eval corpora live in
ai/evals/<skill>/), description-cap (skill <= 300, agent <= 350 chars).
Coding-standards rules (FAIL; SKIP when the skill, or `ai/bin/ai-stack` for the router check, is missing):
cs-file-count, cs-pack-size (stack packs <= 80 lines / 4500 bytes), cs-links, cs-ids, cs-router-table.

WARN rules and the step that flips each one to FAIL (flip = delete its name from WARN_RULES below):
  rule                  | fails today because                          | flip owner
  ----------------------+----------------------------------------------+------------------------------------------
  protected-names       | agent files lack a shell deny per protected  | Step 21 (3d); the opencode.jsonc read/edit
                        | name (the jsonc part already FAILs)          | part is FAIL-level today
  agent-trailing-local-config | no Local*Config*.kt rows in agents     | Step 21 (3d)
  claude-md-head        | CLAUDE.md head vs rules/global.md (P3.6)     | stays WARN until the sync is wanted as hard
Generator rule (`generator`) SKIPs until ai/lib/gen-claude-agents.sh exists; Step 13 makes it live.
"""
from __future__ import annotations

import glob
import os
import re
import subprocess
import sys

# ---- config ----------------------------------------------------------------------------------------------------

REQUIRED_KEYS = ['description', 'mode', 'model', 'permissions']
V1_KEYS = ['tools', 'permission', 'permissionMode', 'hooks', 'effort', 'temperature', 'maxSteps', 'name', 'steps',
           'top_p', 'disable', 'color']
MODES = ['primary', 'subagent']
MODEL_RE_SOURCE = r'claude-agent/(opus|sonnet|haiku)#(low|medium|high|xhigh|max)'
MODEL_RE = re.compile(MODEL_RE_SOURCE + r'\Z')
ACTIONS = ['edit', 'shell', 'subagent', 'read', 'webfetch', 'websearch', 'skill']
MCP_ACTION_RE = re.compile(r'[a-z0-9]+_[\w-]+\Z')
PERMISSION_RE = re.compile(r'\A\s+-\s+\{\s*action:\s*(\w+),\s*resource:\s*"((?:[^"\\]|\\.)*)",'
                           r'\s*effect:\s*(allow|ask|deny)\s*\}\s*\Z')
README_AGENT_RE = re.compile(r'\*\*File:\*\*\s`agents/(\w+)\.md`\s\|\s\*\*Mode:\*\*\s(\w+)\s\|'
                             r'\s\*\*Model:\*\*\s(\w+)\s[\d.]+\s\(`(\w+)`\)')
SKILL_MAX_FILES = 10
SKILL_DESC_MAX = 300
AGENT_DESC_MAX = 350
CONDUCTOR = 'conductor'
# The implementer agent allows `ast-grep -U` by design, so its ast-grep rows differ from the read-only block.
AST_GREP_EXEMPT = ['coder']
# Rules that report WARN today (see the flip-owner table at the top). `--strict` flips all WARNs.
WARN_RULES = ['protected-names', 'agent-trailing-local-config', 'claude-md-head']


class Entry:
    def __init__(self, action, resource, effect, line):
        self.action = action
        self.resource = resource
        self.effect = effect
        self.line = line


class Doc:
    def __init__(self, path):
        self.path = path
        self.keys = {}
        self.entries = []
        self.problems = []


# ---- result collection -----------------------------------------------------------------------------------------

class Report:
    def __init__(self, strict):
        self.strict = strict
        self.lines = []
        self.bad = set()

    def add(self, level, rule, detail):
        if level == 'WARN' and self.strict:
            level = 'FAIL'
        self.lines.append((level, rule, detail))
        if level in ('WARN', 'FAIL', 'SKIP'):
            self.bad.add(rule)

    def warn(self, rule, detail):
        self.add('WARN', rule, detail)

    def fail(self, rule, detail):
        self.add('FAIL', rule, detail)

    def skip(self, rule, detail):
        self.add('SKIP', rule, detail)

    def ok_unless_reported(self, rule, detail):
        """Emits OK when the rule produced no WARN/FAIL/SKIP line so far."""
        if rule not in self.bad:
            self.add('OK', rule, detail)

    def failed(self):
        return any(line[0] == 'FAIL' for line in self.lines)

    def print_all(self):
        for level, rule, detail in self.lines:
            print('%s %s %s' % (level, rule, detail))


# ---- frontmatter -----------------------------------------------------------------------------------------------

def read_text(path):
    with open(path, encoding='utf-8', errors='replace') as handle:
        return handle.read()


def text_lines(path):
    """File lines without line terminators (a trailing newline does not add an empty line)."""
    lines = read_text(path).split('\n')
    if lines and lines[-1] == '':
        lines.pop()
    return lines


def split_frontmatter(path):
    """Splits a markdown file into (frontmatter lines, body lines); frontmatter is None when the file has none."""
    lines = text_lines(path)
    if not lines or lines[0] != '---':
        return None, lines
    rest = lines[1:]
    if '---' not in rest:
        return None, lines
    close = rest.index('---')
    return lines[1:1 + close], lines[close + 2:]


KEY_RE = re.compile(r'([A-Za-z_][\w-]*):\s*(.*)\Z')


def parse_keys(front):
    """Top-level keys. Value = inline text, or the folded/indented continuation joined with spaces."""
    keys = {}
    current = None
    for line in front:
        match = KEY_RE.match(line)
        if match:
            current = match.group(1)
            keys[current] = {'inline': match.group(2), 'block': []}
        elif current is not None and (re.match(r'\s', line) or line == ''):
            keys[current]['block'].append(line)
    return keys


def key_text(key):
    inline = key['inline'].strip()
    if re.match(r'[>|][+-]?\Z', inline) or inline == '':
        text = ' '.join(b.strip() for b in key['block'] if b.strip())
    else:
        text = inline
    if re.match(r'(["\']).*\1\Z', text):
        text = text[1:-1]
    return text


def parse_agent(path):
    front, _ = split_frontmatter(path)
    doc = Doc(path)
    if front is None:
        doc.problems.append('no frontmatter')
        return doc
    doc.keys = parse_keys(front)
    in_perm = False
    for line in front:
        if re.match(r'permissions:', line):
            in_perm = True
        elif re.match(r'[A-Za-z_][\w-]*:', line):
            in_perm = False
        elif in_perm and line.strip():
            add_permission_line(doc, line)
    return doc


def add_permission_line(doc, line):
    match = PERMISSION_RE.match(line)
    if match:
        action = match.group(1)
        if action not in ACTIONS and not MCP_ACTION_RE.match(action):
            doc.problems.append('unknown permissions action `%s` (allowed: %s or <server>_<tool>)'
                                % (action, '/'.join(ACTIONS)))
        doc.entries.append(Entry(action, match.group(2), match.group(3), line))
    else:
        doc.problems.append('permissions entry is not a one-line flow map: %s' % line.strip())


# ---- helpers ---------------------------------------------------------------------------------------------------

def rel(root, path):
    prefix = root + '/'
    if path.startswith(prefix):
        return path[len(prefix):]
    if path == root:
        return ''
    return path


def agent_name(path):
    return os.path.basename(path)[:-3] if path.endswith('.md') else os.path.basename(path)


def upstream_skills(root):
    path = os.path.join(root, 'ai', 'lib', 'upstream-skills.txt')
    if not os.path.isfile(path):
        path = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'upstream-skills.txt')
    if not os.path.isfile(path):
        return []
    lines = [line.strip() for line in read_text(path).split('\n')]
    return [line for line in lines if line and not line.startswith('#')]


def majority_rows(rows_by_agent):
    """Groups agents by their (raw, ordered) rows; returns the majority rows."""
    groups = {}
    for name, rows in rows_by_agent.items():
        groups.setdefault(tuple(rows), []).append(name)
    best = max(groups.items(), key=lambda item: (len(item[1]), sorted(item[1])[0]))
    return list(best[0])


# ---- agent rules -----------------------------------------------------------------------------------------------

def lint_agent_frontmatter(report, root, agents):
    for doc in agents:
        name = rel(root, doc.path)
        for problem in doc.problems:
            report.fail('agent-frontmatter', '%s: %s' % (name, problem))
        if not doc.keys:
            continue
        check_agent_keys(report, name, doc)
    report.ok_unless_reported('agent-frontmatter', '%d agents parse with the constrained format' % len(agents))


def check_agent_keys(report, name, doc):
    for key in doc.keys:
        if key in V1_KEYS:
            report.fail('agent-frontmatter', '%s: V1 field `%s`' % (name, key))
        elif key not in REQUIRED_KEYS:
            report.fail('agent-frontmatter',
                        '%s: unknown key `%s` (allowed: %s)' % (name, key, '/'.join(REQUIRED_KEYS)))
    for key in REQUIRED_KEYS:
        if key not in doc.keys:
            report.fail('agent-frontmatter', '%s: missing key `%s`' % (name, key))
    if 'description' in doc.keys and doc.keys['description']['inline'].strip() != '>':
        report.fail('agent-frontmatter', '%s: description must be a folded `>` block' % name)
    mode = key_text(doc.keys['mode']) if 'mode' in doc.keys else None
    if mode and mode not in MODES:
        report.fail('agent-frontmatter', '%s: mode `%s` is not %s' % (name, mode, '|'.join(MODES)))
    model = key_text(doc.keys['model']) if 'model' in doc.keys else None
    if model and not MODEL_RE.match(model):
        report.fail('agent-frontmatter',
                    '%s: model `%s` does not match %s' % (name, model, MODEL_RE_SOURCE))


def lint_subagent_deny(report, root, agents):
    for doc in agents:
        if agent_name(doc.path) == CONDUCTOR:
            continue
        denied = any(e.action == 'subagent' and e.resource == '*' and e.effect == 'deny' for e in doc.entries)
        if not denied:
            report.fail('agent-subagent-deny', '%s: missing `subagent * deny`' % rel(root, doc.path))
    report.ok_unless_reported('agent-subagent-deny', 'every agent except conductor denies subagent')


def env_row(entry):
    return entry.action == 'shell' and entry.resource == '* .env' and entry.effect == 'deny'


def local_config_row(entry):
    return re.search(r'Local.*Config.*\.kt', entry.resource, re.I) is not None


def lint_trailing_block(report, root, agents):
    tails = {}
    for doc in agents:
        idx = next((i for i, e in enumerate(doc.entries) if env_row(e)), None)
        if idx is None:
            report.fail('agent-trailing-env', '%s: no `.env` deny block' % rel(root, doc.path))
        else:
            tails[rel(root, doc.path)] = [e.line for e in doc.entries[idx:]]
    if tails:
        reference = majority_rows(tails)
        for name, rows in tails.items():
            if rows != reference:
                report.fail('agent-trailing-env',
                            '%s: `.env` block differs from the other agents or is not last' % name)
    report.ok_unless_reported('agent-trailing-env', 'the `.env` block is identical and last in every agent')
    lint_local_config(report, root, agents)


def lint_local_config(report, root, agents):
    withcfg = [d for d in agents if any(local_config_row(e) for e in d.entries)]
    if not withcfg:
        report.warn('agent-trailing-local-config', 'no Local*Config*.kt rows in any agent (lands in Phase 3d)')
        return
    for doc in agents:
        if doc not in withcfg:
            report.fail('agent-trailing-local-config', '%s: missing Local*Config*.kt rows' % rel(root, doc.path))
    report.ok_unless_reported('agent-trailing-local-config', 'Local*Config*.kt block present in every agent')


def lint_shared_block(report, root, agents, rule, label, exempt, selector):
    """Compares the rows selected by the block in every agent that has any; differing agents FAIL."""
    rows_by_agent = {}
    for doc in agents:
        if agent_name(doc.path) in exempt:
            continue
        rows = [e.line for e in doc.entries if selector(e)]
        if rows:
            rows_by_agent[rel(root, doc.path)] = rows
    reference = majority_rows(rows_by_agent) if rows_by_agent else None
    for name, rows in rows_by_agent.items():
        if rows != reference:
            report.fail(rule, '%s: %s block differs from the other agents' % (name, label))
    report.ok_unless_reported(rule, '%s block identical in %d agents' % (label, len(rows_by_agent)))


# ---- skill rules -----------------------------------------------------------------------------------------------

def skill_dirs(root):
    return sorted(d for d in glob.glob(os.path.join(root, 'ai', 'skills', '*')) if os.path.isdir(d))


def count_files(directory):
    return sum(1 for _, _, files in os.walk(directory) for f in files if not f.startswith('.') and f != 'SKILL.md')


def lint_skills(report, root):
    for directory in skill_dirs(root):
        skill_md = os.path.join(directory, 'SKILL.md')
        if not os.path.isfile(skill_md):
            report.fail('skill-name', '%s: no SKILL.md' % rel(root, directory))
            continue
        front, _ = split_frontmatter(skill_md)
        name = parse_keys(front).get('name') if front is not None else None
        name = key_text(name) if name is not None else None
        base = os.path.basename(directory)
        if name != base:
            report.fail('skill-name', '%s: name `%s` != directory `%s`' % (rel(root, skill_md), name or '', base))
        count = count_files(directory)
        if count > SKILL_MAX_FILES:
            report.fail('skill-file-count', '%s: %d files (max %d)' % (rel(root, directory), count, SKILL_MAX_FILES))
    report.ok_unless_reported('skill-name', '%d skills: name == directory' % len(skill_dirs(root)))
    report.ok_unless_reported('skill-file-count', 'every skill dir has <= %d files' % SKILL_MAX_FILES)


def lint_skill_r_ids(report, root):
    pattern = os.path.join(root, 'ai', 'skills', '**', '*.md')
    for path in sorted(glob.glob(pattern, recursive=True)):
        hits = []
        for i, line in enumerate(read_text(path).split('\n')):
            for match in re.finditer(r'\bR-\d+\b', line):
                hits.append('%s@%d' % (match.group(0), i + 1))
        if hits:
            report.fail('skill-r-ids',
                        '%s: %d undefined id(s): %s' % (rel(root, path), len(hits), ', '.join(hits)))
    report.ok_unless_reported('skill-r-ids', 'no R-NN ids in ai/skills')


def lint_skill_evals_dir(report, root):
    for directory in sorted(glob.glob(os.path.join(root, 'ai', 'skills', '**', 'evals'), recursive=True)):
        if os.path.isdir(directory):
            report.fail('skill-evals-dir', '%s: eval corpora belong in ai/evals/<skill>/' % rel(root, directory))
    report.ok_unless_reported('skill-evals-dir', 'no evals/ directory inside a skill dir')


def lint_description_caps(report, root, agents):
    upstream = upstream_skills(root)
    for directory in skill_dirs(root):
        if os.path.basename(directory) in upstream:
            continue
        check_cap(report, root, os.path.join(directory, 'SKILL.md'), SKILL_DESC_MAX)
    for doc in agents:
        check_cap(report, root, doc.path, AGENT_DESC_MAX)
    report.ok_unless_reported('description-cap',
                              'skills <= %d, agents <= %d chars' % (SKILL_DESC_MAX, AGENT_DESC_MAX))


def check_cap(report, root, path, cap):
    if not os.path.isfile(path):
        return
    front, _ = split_frontmatter(path)
    desc = parse_keys(front).get('description') if front is not None else None
    if desc is None:
        return
    length = len(key_text(desc))
    if length > cap:
        report.fail('description-cap', '%s: description %d chars (cap %d)' % (rel(root, path), length, cap))


# ---- coding-standards ------------------------------------------------------------------------------------------

CS_PACK_MAX_LINES = 80
CS_PACK_MAX_BYTES = 4500
CS_RULES = ['cs-file-count', 'cs-pack-size', 'cs-links', 'cs-ids', 'cs-router-table']
CS_SHARED_IDS = ['R1', 'R2', 'R3', 'R6']  # defined per stack pack; SKILL.md only points at them
CS_ID_BULLET_RE = re.compile(r'^- \*\*([^*]+)\*\*', re.M)
CS_REF_RE = re.compile(r'`(references/[^`<>\s]+)`')
CS_TABLE_RE = re.compile(r'^```text router-table\n(.*?)^```', re.M | re.S)


def cs_files(directory):
    """SKILL.md first, then every file under references/ (sorted)."""
    packs = sorted(glob.glob(os.path.join(directory, 'references', '*.md')))
    return [os.path.join(directory, 'SKILL.md')] + packs


def lint_coding_standards(report, root):
    directory = os.path.join(root, 'ai', 'skills', 'coding-standards')
    if not os.path.isfile(os.path.join(directory, 'SKILL.md')):
        for rule in CS_RULES:
            report.skip(rule, 'ai/skills/coding-standards missing')
        return
    cs_file_count(report, root, directory)
    cs_pack_size(report, root, directory)
    cs_links(report, root, directory)
    cs_ids(report, root, directory)
    cs_router_table(report, root, directory)


def cs_file_count(report, root, directory):
    count = count_files(directory)
    if count > SKILL_MAX_FILES:
        report.fail('cs-file-count', '%s: %d files (max %d)' % (rel(root, directory), count, SKILL_MAX_FILES))
    report.ok_unless_reported('cs-file-count', 'coding-standards has <= %d files besides SKILL.md' % SKILL_MAX_FILES)


def cs_pack_size(report, root, directory):
    for path in sorted(glob.glob(os.path.join(directory, 'references', 'stack-*.md'))):
        text = read_text(path)
        lines = text.count('\n')
        size = len(text.encode('utf-8'))
        if lines > CS_PACK_MAX_LINES or size > CS_PACK_MAX_BYTES:
            report.fail('cs-pack-size', '%s: %d lines / %d bytes (max %d / %d)'
                        % (rel(root, path), lines, size, CS_PACK_MAX_LINES, CS_PACK_MAX_BYTES))
    report.ok_unless_reported('cs-pack-size', 'coding-standards packs <= %d lines / %d bytes'
                              % (CS_PACK_MAX_LINES, CS_PACK_MAX_BYTES))


def cs_links(report, root, directory):
    for path in cs_files(directory):
        text = read_text(path)
        targets = [(os.path.dirname(path), m.group(1)) for m in LINK_RE.finditer(strip_code(text))]
        targets += [(directory, m.group(1)) for m in CS_REF_RE.finditer(text)]
        for base, target in targets:
            if re.match(r'([a-z][a-z0-9+.-]*:|#|/|~)', target, re.I):
                continue
            resolved = os.path.normpath(os.path.join(base, re.sub(r'[#?].*\Z', '', target)))
            if not os.path.exists(resolved):
                report.fail('cs-links', '%s: unresolved reference %s' % (rel(root, path), target))
    report.ok_unless_reported('cs-links', 'coding-standards references and links resolve')


def cs_ids(report, root, directory):
    owner = {}
    for path in cs_files(directory):
        seen = set()
        for match in CS_ID_BULLET_RE.finditer(read_text(path)):
            for ident in (i.strip() for i in match.group(1).split(',')):
                if ident in seen:
                    report.fail('cs-ids', '%s: ID %s defined twice' % (rel(root, path), ident))
                seen.add(ident)
                if ident in CS_SHARED_IDS:
                    continue
                if ident in owner:
                    report.fail('cs-ids', '%s: ID %s already defined in %s'
                                % (rel(root, path), ident, rel(root, owner[ident])))
                else:
                    owner[ident] = path
    report.ok_unless_reported('cs-ids', 'coding-standards IDs are unique across SKILL.md and packs')


def cs_router_table(report, root, directory):
    stack = os.path.join(root, 'ai', 'bin', 'ai-stack')
    if not os.path.isfile(stack):
        report.skip('cs-router-table', 'ai/bin/ai-stack missing')
        return
    try:
        proc = subprocess.run(['bash', stack, '--table'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                              universal_newlines=True)
    except OSError:
        report.skip('cs-router-table', 'ai-stack not runnable')
        return
    if proc.returncode != 0:
        report.skip('cs-router-table', 'ai-stack --table failed')
        return
    match = CS_TABLE_RE.search(read_text(os.path.join(directory, 'SKILL.md')))
    if not match:
        report.fail('cs-router-table', 'coding-standards/SKILL.md has no ```text router-table block')
    elif match.group(1).strip() != proc.stdout.strip():
        report.fail('cs-router-table', 'router table in coding-standards/SKILL.md differs from `ai-stack --table`')
    report.ok_unless_reported('cs-router-table', 'router table equals `ai-stack --table`')


# ---- links -----------------------------------------------------------------------------------------------------

FENCE_RE = re.compile(r'^(```|~~~).*?^\1[^\n]*$', re.M | re.S)
LINK_RE = re.compile(r'\[[^\]]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)')


def strip_code(text):
    return re.sub(r'`[^`\n]*`', '', FENCE_RE.sub('', text))


def lint_links(report, root):
    ai_dir = os.path.join(root, 'ai')
    files = sorted(f for f in glob.glob(os.path.join(ai_dir, '**', '*.md'), recursive=True) if '/evals/' not in f)
    for path in files:
        for match in LINK_RE.finditer(strip_code(read_text(path))):
            check_link(report, root, ai_dir, path, match.group(1))
    report.ok_unless_reported('links', 'relative links in %d markdown files resolve' % len(files))


def check_link(report, root, ai_dir, path, target):
    if re.match(r'([a-z][a-z0-9+.-]*:|#|/|~)', target, re.I):
        return
    resolved = os.path.normpath(os.path.join(os.path.dirname(path), re.sub(r'[#?].*\Z', '', target)))
    if not (resolved.startswith(ai_dir + '/') or resolved == ai_dir):  # links that leave ai/ are out of scope
        return
    if not os.path.exists(resolved):
        report.fail('links', '%s: broken link %s' % (rel(root, path), target))


# ---- doc sync --------------------------------------------------------------------------------------------------

DOC_COUNT_RE = re.compile(r'(\d+) agents,? and (\d+) skills|(\d+) agents, (\d+) skills')
MODEL_ROW_RE = re.compile(r'^\|\s*`(claude-agent/[^`]+)`\s*\|\s*([^|]+?)\s*\|', re.M)


def lint_doc_counts(report, root, agent_count, skill_count):
    found = False
    for doc in ('AGENTS.md', 'README.md'):
        path = os.path.join(root, 'ai', doc)
        if not os.path.isfile(path):
            continue
        for match in DOC_COUNT_RE.finditer(read_text(path)):
            found = True
            agents = int(match.group(1) or match.group(3))
            skills = int(match.group(2) or match.group(4))
            if agents == agent_count and skills == skill_count:
                continue
            report.fail('doc-counts', 'ai/%s: states %d agents / %d skills, actual %d / %d'
                        % (doc, agents, skills, agent_count, skill_count))
    if not found:
        report.warn('doc-counts', 'no "<N> agents and <M> skills" statement in ai/AGENTS.md or README.md')
    report.ok_unless_reported('doc-counts', '%d agents and %d skills match the docs' % (agent_count, skill_count))


def actual_models(agents):
    models = {}
    for doc in agents:
        if 'model' in doc.keys:
            model = key_text(doc.keys['model'])
            if model:
                models[agent_name(doc.path)] = model
    return models


def lint_models_agents_md(report, root, models):
    path = os.path.join(root, 'ai', 'AGENTS.md')
    if not os.path.isfile(path):
        report.skip('doc-models', 'ai/AGENTS.md missing')
        return
    documented = {}
    for match in MODEL_ROW_RE.finditer(read_text(path)):
        for name in (n.strip() for n in match.group(2).split(',')):
            if name in documented:
                report.fail('doc-models', 'ai/AGENTS.md: %s listed more than once' % name)
            documented[name] = match.group(1)
    if not documented:
        report.warn('doc-models', 'no model table in ai/AGENTS.md')
    for name, model in models.items():
        if documented.get(name) != model:
            report.fail('doc-models', 'ai/AGENTS.md: %s is %s, frontmatter says %s'
                        % (name, documented.get(name) or 'missing', model))
    for name in documented:
        if name not in models:
            report.fail('doc-models', 'ai/AGENTS.md: unknown agent %s' % name)


def lint_models_readme(report, root, agents):
    path = os.path.join(root, 'ai', 'README.md')
    if not os.path.isfile(path):
        return
    modes = {}
    for doc in agents:
        modes[agent_name(doc.path)] = key_text(doc.keys['mode']) if 'mode' in doc.keys else None
    models = actual_models(agents)
    for match in README_AGENT_RE.finditer(read_text(path)):
        name, mode, family, variant = match.groups()
        if name not in models:
            continue
        expect = 'claude-agent/%s#%s' % (family.lower(), variant)
        if models[name] != expect:
            report.fail('doc-models', 'ai/README.md: %s says %s, frontmatter says %s' % (name, expect, models[name]))
        if modes.get(name) != mode.lower():
            report.fail('doc-models',
                        'ai/README.md: %s says mode %s, frontmatter says %s' % (name, mode, modes.get(name) or ''))


def lint_models(report, root, agents):
    models = actual_models(agents)
    lint_models_agents_md(report, root, models)
    lint_models_readme(report, root, agents)
    report.ok_unless_reported('doc-models', 'model tables match agent frontmatter')


# ---- cross-tree sync (inputs may not exist yet) ----------------------------------------------------------------

def read_lines(path):
    return [line.rstrip() for line in text_lines(path)]


def lint_claude_md_head(report, root):
    claude = os.path.join(root, 'config', 'claude', 'CLAUDE.md')
    glob_md = os.path.join(root, 'ai', 'rules', 'global.md')
    if not (os.path.isfile(claude) and os.path.isfile(glob_md)):
        report.skip('claude-md-head', 'config/claude/CLAUDE.md or ai/rules/global.md missing')
        return
    want = read_lines(glob_md)
    while want and want[-1] == '':
        want.pop()
    have = read_lines(claude)[:len(want)]
    if have == want:
        report.ok_unless_reported('claude-md-head', 'CLAUDE.md head equals rules/global.md')
    else:
        report.warn('claude-md-head', 'config/claude/CLAUDE.md does not start with the full text of ai/rules/global.md')


def protected_core(token):
    return token.lower().lstrip('*').rstrip('*')


def jsonc_deny_cores(path, action):
    pattern = (r'"action":\s*"%s",\s*"resource":\s*"((?:[^"\\]|\\.)*)",\s*"effect":\s*"deny"' % re.escape(action))
    return [protected_core(m.group(1)) for m in re.finditer(pattern, read_text(path))]


def token_regexp(token):
    return re.compile(re.escape(protected_core(token)).replace('\\*', '.*'), re.I)


def lint_protected_names(report, root, agents):
    hook = os.path.join(root, 'config', 'claude', 'hooks', 'file-protection.sh')
    jsonc = os.path.join(root, 'config', 'opencode', 'opencode.jsonc')
    line = None
    if os.path.isfile(hook):
        line = next((ln for ln in read_text(hook).split('\n') if re.match(r'#\s*PROTECTED-NAMES:', ln)), None)
    if not line:
        report.skip('protected-names', 'no `# PROTECTED-NAMES:` comment in file-protection.sh yet')
        return
    if not os.path.isfile(jsonc):
        report.skip('protected-names', 'config/opencode/opencode.jsonc missing')
        return
    tokens = [t for t in re.split(r'[\s,]+', re.sub(r'\A#\s*PROTECTED-NAMES:', '', line)) if t]
    for action in ('read', 'edit'):
        cores = jsonc_deny_cores(jsonc, action)
        for token in tokens:
            if protected_core(token) not in cores:
                report.fail('protected-names', 'opencode.jsonc has no %s deny for %s' % (action, token))
    for token in tokens:
        check_agents_cover(report, root, agents, token)
    report.ok_unless_reported('protected-names',
                              '%d protected names agree across hook, jsonc and agents' % len(tokens))


def check_agents_cover(report, root, agents, token):
    pattern = token_regexp(token)
    missing = [d for d in agents
               if not any(e.action == 'shell' and e.effect == 'deny' and pattern.search(e.resource)
                          for e in d.entries)]
    if missing:
        names = ', '.join(rel(root, d.path) for d in missing)
        report.warn('protected-names', 'no shell deny for %s in: %s' % (token, names))


def lint_generator(report, root):
    gen = os.path.join(root, 'ai', 'lib', 'gen-claude-agents.sh')
    if not os.path.isfile(gen):
        report.skip('generator', 'generator not present')
        return
    dst = os.path.join(root, 'config', 'claude', 'agents')
    if not os.path.isdir(dst):
        report.skip('generator', 'no generated agents directory to check')
        return
    proc = subprocess.run(['bash', gen, '--check', os.path.join(root, 'ai', 'agents'), dst],
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True)
    if proc.returncode == 0:
        report.ok_unless_reported('generator', 'generated Claude Code agents are up to date')
    else:
        first = proc.stdout.split('\n')[0].strip() if proc.stdout else ''
        report.fail('generator', 'gen-claude-agents.sh --check failed: %s' % first)


# ---- main ------------------------------------------------------------------------------------------------------

def usage_error(msg):
    sys.stderr.write('lint-ai: %s\n' % msg)
    sys.stderr.write('usage: lint-ai.py [--root <repo-root>] [--strict]\n')
    sys.exit(2)


def parse_args(argv):
    here = os.path.dirname(os.path.abspath(__file__))
    opts = {'root': os.path.dirname(os.path.dirname(here)), 'strict': False}
    args = list(argv)
    while args:
        arg = args.pop(0)
        if arg == '--strict':
            opts['strict'] = True
        elif arg == '--root':
            if not args:
                usage_error('--root needs a directory')
            opts['root'] = os.path.abspath(os.path.expanduser(args.pop(0)))
        else:
            usage_error('unknown option %s' % arg)
    if not os.path.isdir(opts['root']):
        usage_error('root %s is not a directory' % opts['root'])
    if not os.path.isdir(os.path.join(opts['root'], 'ai')):
        usage_error('%s/ai not found' % opts['root'])
    return opts


def run_all(report, root):
    agents = [parse_agent(p) for p in sorted(glob.glob(os.path.join(root, 'ai', 'agents', '*.md')))]
    lint_agent_frontmatter(report, root, agents)
    lint_subagent_deny(report, root, agents)
    lint_trailing_block(report, root, agents)
    lint_shared_block(report, root, agents, 'agent-find-block', 'find', [], lambda e: e.resource.startswith('find '))
    lint_shared_block(report, root, agents, 'agent-ast-grep-block', 'ast-grep', AST_GREP_EXEMPT,
                      lambda e: e.resource.startswith('ast-grep '))
    lint_skills(report, root)
    lint_coding_standards(report, root)
    lint_links(report, root)
    lint_doc_counts(report, root, len(agents), len(skill_dirs(root)))
    lint_models(report, root, agents)
    lint_skill_r_ids(report, root)
    lint_skill_evals_dir(report, root)
    lint_description_caps(report, root, agents)
    lint_protected_names(report, root, agents)
    lint_claude_md_head(report, root)
    lint_generator(report, root)


def main():
    opts = parse_args(sys.argv[1:])
    report = Report(opts['strict'])
    run_all(report, opts['root'])
    report.print_all()
    return 1 if report.failed() else 0


if __name__ == '__main__':
    sys.exit(main())
