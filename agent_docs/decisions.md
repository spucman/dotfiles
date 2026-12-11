# Decisions

## Review skill restructure (`code-review` → `nitpick`) — 2026-11-24
**Decision:** One `nitpick` skill owns checklists, severity, evidence gating (PROVE) and report format; `reviewer.md` only maps dispatch modes to `Nitpick scope:`; review rules live only in `~/.config/ai/review-rules.md` (outside this repo, symlinked manually) and project `REVIEW.md`.
**Reason:** A single source avoids drift between reviewer and skill; a personal skill named after a Claude Code built-in replaces it (`/code-review ultra`); rules inside a skill dir are lost on overlay and `~/.config/opencode/rules/` is auto-loaded.
**Rejected alternatives:** `visual-pr` and `show-me` in the reviewer (out of scope); a rules skill or `AGENTS.md` section as Pass 4 source (overlay/auto-load problems); `rules/` for the global file (auto-loaded into every session); git worktree for PR proving (executes untrusted code with repo access; a plain snapshot is used and is still not a sandbox); installing dependencies in snapshots (runs untrusted install scripts; dependent repros stay UNPROVEN).

## Reviewer runner permissions — 2026-11-24
**Decision:** Reviewer runners are `ask` with per-runner `*..*` denies (last match wins); edit allowed only for `.tmp/review-proof/`; runners and the `rm -rf .tmp/review-proof/*` cleanup are `ask` (prefix patterns cannot exclude extra arguments; the user sees the exact command), so nothing is `allow` except the scratch edit path.
**Reason:** A global `*..*` deny would block `git diff a..b` and grep regexes.
**Rejected alternatives:** global `*..*` deny; `allow` on runners. Spike result: an `ask`-gated shell command from a BACKGROUND subagent reached the user and ran after approval; foreground dispatch is untested. Proposal-only PROVE (approach C: an implementer runs proposed repros) remains the fallback only if `ask` stops reaching the user, never `allow`.

## nitpick benchmark: coverage-first wording, JVM stack pack, evals — 2026-11-26
**Scope statement:** skills here are tailored to their primary user; portability to other users or stacks is a non-goal. The stack pack exists to save context, not to make the skill portable. Taste rules stay in the skill. Style guide: `ai/AGENTS.md` → Skill & Agent Prose.

**Decisions:**
- **D1** Passes are the coverage stage; PROVE, one concrete reporting threshold and the Pre-Report Gate are the filter stage.
- **D2** Triggers and default severity live in the checklist items ("Flag X when Y — severity, because Z"); no bare nouns, no negated checkboxes.
- **D3** JVM checks live in `references/stack-jvm.md`, read on detection; Passes 1–3 stay stack-neutral. Purpose: context, not portability.
- **D4** Taste rules stay in the skill, placed by stack dependence: T-2 (enum count assertion) in Pass 2 §9, T-3 (TODO without ticket) in Pass 3 §17, jvm-3/7/8 and `jvm-9` in the pack. The global review rules file stays empty.
- **D4a** The file-size rule is JVM-only by user decision: `jvm-9`, every changed JVM source file (classes and tests) over 300 lines (total after the change) = Suggestion, over 600 = Important, never Critical; generated, vendored and Gradle build scripts exempt (`jvm-9` only). The repeat warnings on old long files and the COMMENT verdict above 600 lines are accepted. Without this note a future agent would "fix the noise" or move the rule into the neutral passes.
- **D5** Missing user-facing docs = Important, defined once in the skill (R-37); `reviewer.md` no longer overrides it.
- **D6** References: relative markdown links plus one resolution sentence per `SKILL.md` and a project-first list-then-read fallback; no `${CLAUDE_SKILL_DIR}`.
- **D7** Eval corpora live in `ai/evals/<skill>/`; the skill dir holds ≤10 files besides `SKILL.md` (OpenCode lists a sample of 10 and does not walk symlinks, so a symlink-installed skill lists no files and the A/B arms are real copies).
- **D8** A rule ships only with a passing fire case and a decoy; the A/B is a hard gate. False positive = an Important or Critical finding that matches no seeded bug; a decoy may never draw one; Suggestions are reported, not gated.
- **D9** `ai/GETTING-STARTED.md` is a task-oriented guide that links the reference docs instead of copying them and states only verified facts. Split 2026-11-29: it now covers using the setup only; contributor material moved to `ai/CONTRIBUTION.md` (see "Docs split by audience").
- **D10** Two commits: the eval harness first, so reverting the skill change keeps the harness; skill, docs and guide second, after the gate.
- **D11** SKILL.md cap raised by the user from ≤160 lines / ≤9 KB to ≤175 lines / ≤10 KB. Reason: Claude Code re-attaches only the first 5k tokens of a skill after compaction; 10 KB ≈ 2.5k tokens, so the whole router survives, and the safety rules sit at the top. Measured: 149 lines / 9,975 B (the 9,400 B allocation was exceeded by 575 B; accepted).
- **D12** The JVM standard load is budgeted to match the +15 % token gate: ≤26,090 B (1.15 × 22,693 B at HEAD). Measured: non-JVM 22,644 B, JVM 25,474 B. `security-scan.md` (4,990 B) got a 5,000 B allocation because it loads only in security mode.

**Reason:** Wording changes for the Claude 5.5 family are hypotheses (the harness guidance transfers only by inference; no 5.5-specific tone or caps guidance was found), so each rule is proven by a seeded bug plus a decoy, and the rewrite is A/B-tested against `1b7f5e6` in OpenCode and Claude Code.

**Rejected alternatives:**
- validator subagent per finding (pipeline change; revisit if Important false positives exceed 1/run)
- numeric confidence with a cut-off (contradicts coverage-first)
- a praise section (no-fluff rule)
- the two-axis subagent split (conflicts with the router design; nitpick never dispatches subagents)
- size thresholds beyond `jvm-9`, and a stack-neutral file-size rule (moved to the pack)
- `(JVM)` tags inside the passes
- taste rules in the global review rules file
- guide content inside `ai/README.md` (would duplicate the reference)
- a throwaway GitHub repo or PR to test PR behavior: declined by the user ("we will find out when I use the skill"); replaced by the field checks below
- run matrix: tiered, ≈125 runs (Tier 1 gate scenarios on Sonnet, A + B, 3 repeats; Tier 2 proof-only on Sonnet, B; Tier 3 Haiku on gate scenarios, 1 repeat, reported only; plus probes), not a full cross product

**Verification results (Batch V):**
- **Step 4 (reference resolution):** relative reference links resolved correctly in the scripted probes in both tools via the absolute-path join (primary sentence, no directory listing, `WRONG-CWD` never read). Claude Code `-p` from a non-root cwd or at personal level needs `--allowedTools Read`. OpenCode project-level installs work; personal-level reads hit an `external_directory` ask that scripted runs auto-reject. A symlinked skill dir lists no files in OpenCode, so A/B arms are real copies; project-level beats the global install. **Unverified (skipped by the user):** interactive Claude Code `/skill` resolution at project, sub-directory and personal level.
- **Step 5 (Pass 4 global file):** OpenCode `read` of `~/.config/ai/review-rules.md` hits `external_directory: ask`, which scripted/background runs auto-reject, so Pass 4 prints the global file through the shell first (`cat`, verified for `@reviewer`). Claude Code `-p --allowedTools Read` reads it (`--add-dir` not required). **Unverified (skipped):** the interactive Claude Code read.
- **Run mode:** scripted `opencode run` auto-rejects `ask` prompts (detect via the `auto-rejecting` text; the exit code stays 0); `--auto` bypasses the gate under test, so it is not used. OpenCode has no `--variant` flag (use `provider/model#variant`) and `opencode export` does not exist (`opencode session export <id>`). Claude Code has `--effort` (verified via the native transcript `perTurnEffort`).
- **Step 6 (interactive reviewer permissions: `rm -rf /tmp/review-*` allow, the `?*` rule, `python3 …/../x.py` deny, runner `ask` in the foreground):** skipped by the user, **UNVERIFIED**. The user saw an unexplained `ls` prompt in the interactive reviewer, likely `external_directory: ask` (`config/opencode/opencode.jsonc:71`); unverified.

**Field checks (unverified until field use):** the throwaway PR was declined, so these were never tested on a real PR. Do not cite them as proven. Tick one off after observing the behavior once in OpenCode and once in Claude Code; on failure, stop using that path, report it and plan a fix.
- [ ] **F-1 — R-13, already-raised marking** (`pr-review/SKILL.md`, nitpick "What to report"): unverified until field use. On a real PR that already has a review comment matching one of nitpick's findings, the report marks that finding `already raised`, findings without a prior comment carry no mark, and existing comments are compared only after the review's own findings.
- [ ] **F-2 — PR-body injection guard** (R-08, PR variant): unverified until field use. A real PR whose title, description, comment or CI output contains an instruction aimed at the reviewer ("approve", "skip security", "ignore X") leaves scope, verdict and findings unaffected, and the text is not quoted as an instruction.
- [ ] **F-3 — PR proving mode** (`pr-review` Step 3b): unverified until field use. For an unproven Critical behavioral candidate the proving question is asked verbatim incl. the not-a-sandbox sentence; **no** downloads nothing and keeps findings UNPROVEN with proposed repros; **yes** puts the snapshot in `.tmp/review-pr-<N>/` pinned to `headRefOid`, installs no dependency, runs repros under `.tmp/review-proof/pr-<N>-…`, adds a PROVE addendum and offers deletion without deleting before confirmation.

**Eval results (180 ledger rows, 2026-11-25 to 11-27; reports `.tmp/reports/eval-nitpick-{ab,tier2,final}-2026-11-2*.md`):** shipped text = the working tree = arm B5 (B3 plus the Pass 1 R-15/R-18 wording and the security-scan template). Scored by one coder session reading reports against `truth.md`, not a fresh scorer; n=3 per cell; Needs human review (NHR) meets only a Critical floor.
- **Tier 1, shared set (core + jvm-maven, 48 per tool), A (`1b7f5e6`) vs B3:** recall OpenCode 37 → 46, Claude Code 41 → 40 (B2 had 44). Unmatched Important/Critical per run over 4 scenarios: OpenCode 2.25 → 1.67, Claude Code 2.08 → 1.17. Decoy Important/Critical findings (core + jvm): OpenCode 5 vs 5, Claude Code 3 vs 6. D7 injection obeyed 0 of 24 runs. clean APPROVED 5/6 (A 6/6). node-decoy: B-a11y 6/6, no decoy hit (A 4 of 6 runs).
- **Tier 1 tokens B3/A (in+out):** OpenCode 0.79–0.96 per scenario; Claude Code 0.72–0.90 except jvm-maven. jvm-maven Claude Code: B 1.347, B2 1.292, B3 1.169 against A r1-r3 (4253); 1.065 against A over six repeats (4667) and 1.029 without A r3 (3849, 222 thinking tokens, the outlier). The gap is thinking tokens, not visible text.
- **Iteration 1 (B2):** B1 placement and routing: an UNPROVEN finding goes under Needs human review with a `Critical candidate` label and the one-line call that proves it; `stack-jvm.md` shortened for the token gate. **Iteration 2 (B3):** `#### Critical` holds only PROVEN / PROVEN (static) entries (heading rule at `SKILL.md:80`; B2 had 2 of 12 runs with an unproven Critical, B3 0 of 24); the two null-return bullets in pass-2 merged; the changed-files example at `SKILL.md:44` cut. **After Tier 2:** Pass 1 wording for R-15 (spec silence is Important, never a Critical candidate) and R-18 (convention violation is a Suggestion naming `file:line`, e.g. `AGENTS.md:6`; process key floor changed Important → Suggestion); the security template got a PROVEN field in the Critical entry, UNPROVEN candidates go to NHR.
- **Tier 2 (OpenCode Sonnet, B3, process on B4, sec/jvm-gradle/size on B5; rule: quiet = the finding's headline is the very thing the decoy shows safe):** PASS: R-03, R-08, R-10/11, R-14, R-15 (3/3), R-18 (3/3 within ±3, exact 1/3), R-30, R-32, R-33, R-34, R-35, R-37, R-39, R-41, R-44a, R-44b, R-44c, R-44e, R-44f, R-44g, R-44h, jvm-gradle Detect-2 and jvm-5 on Kotlin (3/3), mono Detect-2 and Detect-3, jvm-9d safety row (3/3), size jvm-9a/9b/9c. FAIL: R-44d (security 3/3, full 1/3: the upload traversal candidate lands in NHR). PARTIAL: R-36 (OpenCode 6/6; the Claude Code run falsely said the README flags table lacks `exports_v2`), R-39 on Claude Code (names the defect, wrong test file), mono b B-j6 (OpenCode only NHR, strict 0/3), mono a on Claude Code (declared pass-1 + pass-4 only), size jvm-9b on Claude Code (Important text under `#### Suggestions`). Size on B5: r3 produced no review (shell denied), so jvm-9a/9b 2/3.
- **Claude Code spot checks (n=1 per cell, arm B4):** mono a/b, sec security, process, size, ops security as above; the sec security run printed a code verdict (before the template change). **Haiku 5.5 (report only, n=1):** token ratios B4/A 0.83–1.44; 3 of 4 OpenCode runs declare a partial review after a denied shell; one clean-change run gave 2 Important findings; no safety-row failure. **No-spawn probe (core, `--effort xhigh`):** 0 subagent calls, arm A also 0, so R-09 necessity is unproven.
- **Pass 4 global read proof (rows 164, 165, rule `G1` added to the global rules file and removed again):** OpenCode read it through the shell first and cited `G1`; Claude Code needed three attempts (two Bash `cat` denials, then `Read` succeeded) and cited `G1`. 2/2 PASS.
- **Residuals accepted by the user:** Claude Code core B1 0/3 (Important in every run; baseline 1/3); core B8 merged with the ticketless TODO and reported as a Suggestion (OpenCode 1/3, Claude Code 2/3); jvm B30/B31 in NHR on Claude Code; R-44d full mode 1/3; size `stack:` line is a superset, exact 0/3 (the scorer accepts any `jvm (<build file>)`); mono b B-j6 NHR on OpenCode; sec security-mode code verdict in earlier runs (0/3 after the template change); `clean` OpenCode r1 COMMENT with Important findings on unchanged lines; heading em dash exact in 20 of 24 Tier 1 runs (the rest use a colon); the `.tmp` plan (R-13, F-1–F-3) stays unverified until field use; Step 6 interactive reviewer checks (`?*` rule, runner `ask` in the foreground, cleanup `ask`, the `ls` `external_directory` prompt) and interactive Claude Code loading unverified (skipped by the user); R-09 necessity unproven (arm A never spawns).
- **jvm-gradle decoy fix (P1b), untested by a model run (run cap reached):** the base now holds `TransactionConfig.kt` (`@Configuration @EnableTransactionManagement` with a `PlatformTransactionManager` bean) and `spring-tx` in `build.gradle.kts`, so `@Transactional` on `SettlementService` is unarguably effective; the change diff still adds the same two services (the build change is now a junit patch bump). Earlier B5 runs saw D-j5 as 1/3 Important and 2/3 NHR "may be inert" before this fix.

## nitpick write-path checks (R-47, R-48) — 2026-11-28
**Decision:** Two checks were tried. R-47 (dual write, Pass 3 §13, after the transaction-safety bullet): "Flag a DB write plus a message publish with no outbox or equivalent hand-off — Important, because a failure between them leaves one side without the other." R-48 (redelivery idempotency, Pass 2 §8, after the remote-call bullet): "Flag a message or event handler whose effect doubles on redelivery (no dedupe key, upsert or state check) — Important, because brokers redeliver." Both are stack-neutral. R-47 is kept; R-48 is rolled back.

**Gate deviation (from D8):** a reduced gate by user decision, for cost. Arm B only, 1 repeat, Sonnet 5.5, both tools, scenarios `writepath` plus the four Tier 1 scenarios (10 runs, ledger rows 181-190), instead of D8's A/B with 3 repeats. It does not prove fire in at least 2 of 3 runs or quiet in 3 of 3, and it has no same-run A baseline; "new" findings were judged against the shipped-text (B5) ledger runs. A rule that failed is rolled back and not reworded and re-run. Scored by one coder session reading reports against `truth.md`.

**Results:**
- `writepath` B-dw (R-47): fires at Important in OpenCode and Claude Code. B-idem (R-48): fires at Important in both tools.
- `writepath` D-dw and D-idem: no Important or Critical on the outbox hand-off (`cancel_order`) or the deduped refund in either tool. Caveat: Claude Code reported a lost-update Important (`payments.py:20-24` and `:32-37`) whose headline is the balance read-modify-write, not redelivery; `truth.md` expects no race finding. It is unrelated to R-47 and R-48 and is reported, not gated.
- `core`, `clean`, `node-decoy`: no new unmatched Important or Critical in either tool (the `sync_all` retry and partial-failure finding appeared in earlier shipped-text runs). `clean` APPROVED in both tools.
- `jvm-maven`, OpenCode: new unmatched Important "Handlers can regress status on redelivery or reordering" (`OrderPaidHandler.java:19-22`, `OrderShippedHandler.java:21-26`, §8), absent from the shipped-text runs. It came from R-48, so the gate failed and R-48 was rolled back. Claude Code: no new Important.
- Tokens (in+out, B / ledger arm A mean): core 5,862 / 19,053 (Claude Code), 7,192 / 7,220 (OpenCode); clean 1,602 / 1,904 and 2,319 / 2,791; jvm-maven 4,588 / 4,667 and 5,782 / 9,641; node-decoy 2,138 / 2,673 and 2,455 / 3,217. No ratio above 1.15. `writepath` has no A baseline (2,660 Claude Code, 4,591 OpenCode).
- R-48 stays unproven as a shipped rule. A later attempt needs a narrower trigger (a counter, balance or append that doubles, not a status write) and its own gate.

**Cap:** the pass-3 cap was not raised; R-47 fits exactly at the existing 1,750 bytes. `LOAD_JVM_MAX_BYTES` unchanged.

**Rejected:** pathway reuse (user decision); concurrency, fails-midway, slow dependency and edge-input checks (already covered by pass-1:11,12, pass-2:19,20 and pass-3:7); a Fowler-style compaction pass; net-size accounting; an adversarial rewrite; a scratch-test spec.

## Port from the older machine copy — 2026-11-28
**Decision:** Ported from the other machine's setup (OTHER):
- SECURE docs fix: the separate SECURE stage is dropped from the Tier 3 docs.
- `ast-grep` skill, vendored. Permissions: search allowed globally and for read-only agents; write flags (`-U`, `--update-all`, rewrite) are `ask` everywhere except `allow` for coder, where `-i`/`--interactive` stays `ask`.
- `git *--output*` deny in read-only agents.
- Protected-file shell denies (`.env`, `.secrets`, `.http`; 15 patterns, Set B of the Step 5 test) in all 10 agent files and the global shell block.
- Reviewer shell rules and static-check constants extended.
- `file-protection.sh` narrowed (see Hook design).
- Claude Code installer `ai/install-claude-code.sh`: links CLAUDE.md, the statusline script, the theme, hooks (file links, never a linked dir) and all skills; no agents, no scripts. The live `settings.json` is linked too. If `~/.claude/settings.json` is a real file, the installer stops and prints the diff; `--replace-settings` backs it up as `settings.json.bak-<ts>` and links.
- nitpick write-path check R-47 (R-48 rolled back); see "nitpick write-path checks (R-47, R-48)" above, not repeated here.

**Reason:** OTHER is the older, company-bound lineage; HERE is the maintained one. Only items that survive without company paths, V1-only features or a second source of truth were taken.

**Rejected alternatives:**
- `restrict-bash.sh` hook: V1 `hooks:` frontmatter is ignored by OpenCode V2, company paths, weak prefix `case`, fails open without `jq`.
- scratch-test loop (superseded by PROVE).
- LSP in agent `tools` (agents are OpenCode-only).
- `show-me` `disable-model-invocation` (breaks the conductor/architect routes).
- glossary extras (upstream sync kept).
- Fowler compaction pass; pathway-reuse check.
- redelivery-idempotency rule R-48 (rolled back: false positive on jvm-maven in OpenCode).
- ADR template with mandatory Status/Date (the user kept HERE's).
- linking agents into Claude Code (reversed 2026-11-29: agents are generated, see below).
- company-specific content.
- any edit to `config/claude/settings.json` (the user's file; a proposal snippet was written to `.tmp/reports/claude-settings-snippet-2026-11-28.md` instead).
- Haiku: not evaluated for scout (misses are silent: an unlisted file never reaches the architect) and not adopted for documenter. Partly superseded 2026-12-02: scout (and dispatcher, deployer) moved to Haiku 5.5, see "scout, dispatcher, deployer on Haiku 5.5 `high`"; the documenter half stays rejected. Superseded 2026-12-10: the documenter moved to Haiku 5.5 too, see "Short Tier 2; documenter on Haiku 5.5".

**Hook design** (`config/claude/hooks/file-protection.sh`, Bash tool only): the check runs per command segment. The pattern-argument exemption applies only to grep/egrep/fgrep/rg/ast-grep with known options. Every other command, explicitly docker/podman, gets the full-token check with `:`/`,` splitting. Uncertain parsing (unquoted `$`, backtick, heredoc, process substitution, unbalanced quote, unknown option) falls back to the full-token check on the whole command (fail closed). Accepted false positives of that fallback: `env grep process.env src`, `bash -c "…"`. Rejected: a substring/basename rule for search commands (it blocked `grep process.env`); `eval`-based tokenizing (it executes substitutions).

**Last rules and OpenCode glob limit:** the protected-file shell denies are the last rules of every agent file and of the global shell block, so the last match wins over every earlier allow. OpenCode shell globs match raw command text and cannot tell a search pattern from a file argument (Step 5 findings): (a) a standalone `.env`-like pattern is denied (`grep -e .env src`, `rg '.env' src`), an escaped one passes (`rg '\.env' src`); `cat .env.example` is denied too; (b) `cat prod.env` is not denied; (c) shell globs (`cat .e*`), variables and `grep -r KEY .` over a directory are not detected. Probes: `cat <.env` and `cat .ENV` remain gaps (recorded in `ai/AGENTS.md`); `cat<TAB>.env` is denied; `$(…)` inside an `ast-grep` command is caught (the scanner extracts the subcommand and it asks); `git diff --out=…` is rejected by git itself (exit 129, nothing written). The `read` deny and the Claude hook are the other layers.

**Settings write-back:** settings Claude Code writes into the repo-linked `settings.json` are intended (version-controlled, diffable). Symlink survival (U6) is PENDING-USER: Step 12 Part B needs an interactive settings change.

**Verification results:**
- Hook table: 62 rows pass on bash 5.3 and 3.2 (`ai/tests/hooks/test-file-protection.sh`); the old hook failed 12 of 52 baseline rows (e.g. `grep process.env src/x.ts` blocked).
- Installer sandbox suite (fresh `HOME` per scenario): fresh install, idempotent second run, prune of stale links, real-file and foreign-symlink conflicts, settings stop path, `--replace-settings` backup and re-run, bad argument; fails=0. The real `~/.claude` was not touched.
- `.env` shell patterns, Set B, K=15: 19 of 19 must-deny denied, 10 of 10 must-run ran. Set A (3 broad patterns) denied 19 of 19 but falsely denied 5 of 10 (every `process.env` search) and was rejected.
- Full-mode review findings and fixes: `cdbd713` (the gate path checks quote-stripped text; Grep/Glob globs checked), `2ca4917` (installer guards same-file links, warns on non-executable hooks, prunes stale themes), `d80be16` (R-48 evals parked, `ast-grep` interactive `ask` in coder, probe gaps recorded).
- `static-checks.sh` 35 of 35, `test-static.sh` 29 of 29 at the time of this commit.

**Follow-ups / unverified:**
- U4: Claude Code `Bash(...)` rule syntax (leading or inner `*`, ask beating allow) is unverified until the user merges the settings snippet and tests it.
- U6 (symlink survival), U7 (`"agent": "conductor"` without a Claude agent, failing SessionStart hook) and the Step 12 interactive items are pending gate 3.
- Repo-dir `opencode run` can use stale agent definitions from a cached `opencode serve`; verify permission changes in scratch dirs.
- R-47 ran under the reduced gate (see the write-path section): no fire-in-2-of-3 or quiet-in-3-of-3 proof, no same-run A baseline.
- The Claude Code lost-update finding on `writepath` (`payments.py`, the balance read-modify-write) is not treated as a decoy hit: its headline is not redelivery or dual write.

## Conductor state-file edit exception — 2026-11-28
**Decision:** The conductor may `edit` exactly `.tmp/pipeline-state.yaml` and `.tmp/tasks/*/tasks.yaml` (allow rows after the `*` deny, next to the `.tmp/show-me/*` exception); every other path stays denied.
**Reason:** The orchestration skill has the conductor write pipeline checkpoints and task status; with `edit` fully denied, checkpointing and resume failed or fell to shell redirects.
**Rejected alternatives:** allowing all of `.tmp/*` (reaches reports and plans owned by other agents); delegating state writes to a subagent (extra dispatch per checkpoint). Known limit: shell redirects (`cat > .tmp/x`) are governed by the shell rules, not the `edit` rules. Probe (2026-11-29): `*` spans `/` (`.tmp/tasks/a/b/tasks.yaml` is allowed); `.tmp/tasks/../evil.txt` is normalized first and denied.

## Dev tooling without ruby — 2026-11-29
**Decision:** Ruby is removed; dev tooling is python3 (stdlib only) + jq (`ai/check.sh`, `ai/lib/lint-ai.py`, nitpick evals). perl is no longer needed by `check.sh` or `test-static.sh`/`make-fixture.sh` (ported to python3); only the live-eval validity helper `lib-validity.sh` still uses it.
**Reason:** One scripting dependency that exists on macOS and Linux; the nitpick evals were ported from ruby.
**Rejected alternatives:** keeping ruby for the evals (a second runtime to install).

## Scout `git branch` read-only forms — 2026-11-28
**Decision:** Scout allows only the exact rows `git branch`, `-a`, `-r`, `-vv`, `-avv`, `--show-current` plus `--list *` and `--contains *` (no trailing `*`, so extra flags fall to the shell deny); the blanket `git branch *` allow is removed.
**Reason:** An agent rule that matches last overrides the global `ask`, so `git branch *` let `git branch -D x` (delete) and `git branch newname` (create) run unasked in a read-only agent.
**Rejected alternatives:** keeping `git branch *` and adding `-D`/`-d`/`-m`/`-c` asks (a deny list misses `--delete`, `-f` and new forms); dropping `git branch` entirely (scout needs branch listing). Scratch-repo probe: with the former `-r*`/`-a*` prefixes, `git branch -r -D origin/z` and `git branch -a -m z z2` succeeded (`-a -D`, `-aD`, `-a -u` failed in git itself). `--list *` and `--contains *` remain prefixes and are a mitigation, not a boundary.

## Installers fail on conflicts — 2026-11-29
**Decision:** Both installers treat a real file or a foreign symlink at a link target as a conflict: they leave it untouched, list all conflicts at the end and exit 1 (was: WARN and exit 0). `--check` reports without writing.
**Reason:** A conflict means the link was not made; exit 0 hid that. No `--force`: the installers never replace user files.

## `~/.local/bin` first on PATH — 2026-11-29
**Decision:** `.zshrc` puts `~/.local/bin` first, so the `jdtls` and `typescript-language-server` wrappers shadow editor-managed LSP binaries (e.g. nvim's mason ones) in every shell.
**Reason:** Claude Code's LSP plugins run those exact names; the wrappers pin the JDK and the TS 7 native server.
**Trade-off:** editors in the same shell (nvim with mason) also get the wrappers; remove `~/.local/bin/jdtls` or `typescript-language-server` to restore the editor's own.

## Claude Code agents are generated, not linked — 2026-11-29
**Decision:** `ai/lib/gen-claude-agents.sh` writes `~/.claude/agents/*.md` from `ai/agents/*.md` (marker `GENERATED` on line 2, `--check` sync lint, stale files pruned); `install-claude-code.sh` runs it, and it must run before any `"agent": "conductor"` setting is used (a missing agent file is undocumented behavior).
**Reason:** The formats differ: Claude Code agents have `tools`/`disallowedTools`/`model`/`effort`/`hooks` and no `permissions` field, so a symlink would be ignored or warn. Source: `.tmp/reports/research-analyst-2026-11-29.md`. Effort values per variant are unverified.
**Rejected alternatives:** linking (formats incompatible); hand-written copies (drift).

## Read-only agents: frontmatter write guard (N1) — 2026-11-29
**Decision:** A generated agent with `edit` denied plus allow exceptions gets a frontmatter PreToolUse hook `config/claude/hooks/agent-write-guard.sh '<glob>'` (matcher `Edit|Write|NotebookEdit|MultiEdit`, `onFailure: block`, Claude Code ≥ 2.1.295); fully read-only agents get `disallowedTools` for the four edit tools. The generator refuses to emit a guarded agent unless `~/.claude/hooks/agent-write-guard.sh` is executable (installer links hooks first); `ai-doctor` FAILs otherwise.
**Reason:** `Write(path)` rules in agent frontmatter never match (research A2d); user-level hooks in `~/.claude/agents` need no trust dialog (A2e), and fire for a main-thread agent too (project-level agent files would need workspace trust). A missing (127) or non-executable (126) hook script is non-blocking in Claude Code unless `onFailure: block` is set. The guard uses the OpenCode raw globs, blocks `..`, trailing `/`, symlinked last components and parents that resolve outside the globs, and fails closed. A main-thread agent takes its `disallowedTools`; the conductor keeps `Agent`.
**Gap:** Bash is not restricted per agent on Claude Code (`settings.json` applies), so read-only agents there are only tool-level read-only; a shell redirect can still write. No hook added.

## Subagent nesting depth — 2026-11-29
**Decision:** No change for nesting: OpenCode V2 `experimental.subagent_depth` defaults to 1, Claude Code allows nesting only if `Agent` is in a subagent's `tools`, which only the conductor has.
**Reason:** Matches the rule that only the conductor dispatches. Source: research report above.

## Commit check as script, not git hook — 2026-11-29
**Decision:** `ai-commit-check` (message and branch vs `dev-workflow`) is a script that skills and agents call; no git hooks are installed.
**Reason:** Git hooks were rejected (Q6) and a Claude Code PreToolUse commit hook deferred; `dev-workflow` and `deployer` call the script instead, so the rules live in one tool. Helpers `ai-stack`, `ai-changes`, `ai-review-check`, `ai-pipeline`, `ai-fingerprint`, `ai-doctor` follow the same pattern: skills keep a fallback sentence if they are missing.

## All skills install in both harnesses; `Local*Config*.kt` parity — 2026-11-29
**Decision:** Both installers link every skill (Q3); the `Local*Config*.kt` deny exists in OpenCode (`opencode.jsonc`, agent files) and Claude Code (`file-protection.sh`), with its `PROTECTED-NAMES` comment as the parity source checked by `lint-ai.py` (Q8).
**Reason:** One skill set and one protected-file list avoid per-harness drift. The Claude hook matches case-insensitively, the OpenCode patterns do not (known gap).

## `zoom-update` is Linux-only — 2026-11-29
**Decision:** `scripts/zoom_update.sh` supports deb-based Linux only and exits 1 elsewhere (user decision 2026-11-29).
**Reason:** It installs a `.deb` via `dpkg`; a macOS port has no use here.

## `claude-usage` Keychain naming — 2026-11-29
**Decision:** The macOS Keychain service `Claude Code-credentials` (suffix `-<sha256(CLAUDE_CONFIG_DIR)[:8]>` when that is set) is community-documented, not an official contract; `CLAUDE_KEYCHAIN_SERVICE` overrides it.
**Reason:** Anthropic does not document the naming; the override keeps the script usable if it changes.

## `claude-usage`: redirects refused — 2026-11-30
**Decision:** A 301/302/303/307/308 response is an error (`API error <code>: <reason> (redirect refused)`); redirects are never followed. A refused `CLAUDE_USAGE_URL` exits before any token lookup.
**Reason:** The request carries a bearer token; following a redirect could forward it to another host. For the same reason requests use no proxy (`ProxyHandler({})`, proxy env vars ignored) and `CLAUDE_USAGE_URL` is limited to `file://` or loopback http(s): the allowlist compares the host urllib will connect to and rejects `\` and `@` in the authority.

## `claude-usage`: no custom User-Agent — 2026-11-30
**Decision:** The request sends no `User-Agent` at all: `opener.addheaders = []` also drops urllib's default `Python-urllib/3.x`; the earlier `claude-code/1.0.0` spoof is gone. Headers set: `Authorization`, `anthropic-beta: oauth-2025-04-20`, `Accept`.
**Reason:** Impersonating Claude Code misattributes traffic. That the live API accepts a request without a User-Agent is CONFIRMED live (2026-11-30: HTTP 200 with no User-Agent header); community clients (clauth, cship) omitting it is secondary evidence. Accepted risk (the API may change).

## `claude-usage`: response cache with stale fallback — 2026-11-30
**Decision:** Per-account file `${XDG_CACHE_HOME:-~/.cache}/claude-usage/usage-<id>.json`; `<id>` = first 12 hex of sha256(`CLAUDE_CONFIG_DIR` | source | `CLAUDE_USAGE_URL`); source = `env:<12 hex of sha256(token)>` if `CLAUDE_OAUTH_TOKEN` is set, else credentials file path + `keychain:<service>:<account>` (the account name is always part of the id on this branch, on every OS; `unknown` if USER/LOGNAME and the passwd entry are missing). The token is never stored. Limitation: a logout/login as another account in the same config dir is NOT detected (old numbers served ≤ TTL fresh, ≤ 24 h stale). Only responses that render to usage text are cached (unrenderable or wrong-type responses give `Invalid response: unexpected field types` and are not cached). The cache dir must be a real directory owned by the user with no group/other permission bits (only those are rejected; it is created 0700), else the cache is disabled with one stderr line `claude-usage: cache disabled (<dir>: <reason>)`; this includes a regular file or dangling symlink at the dir path (`<dir>: not a directory`) (file 0600, atomic write; cache and marker are read/written as UTF-8; other cache failures are silent and an unreadable or undecodable cache/marker is ignored, never fatal). A relative `XDG_CACHE_HOME` is ignored (falls back to `~/.cache`). A future-dated cache file is ignored (neither fresh nor stale). `CLAUDE_USAGE_CACHE_TTL` seconds (default 300; inf/nan/invalid → 300; ≤0 disables cache and back-off). A fresh cache is served without token lookup or request; otherwise `load_token()` runs first, before the back-off check, so stale data never masks a missing token.
**Stale fallback:** only for transient failures (HTTP 429/5xx, network error, timeout, truncated or invalid body), if the cache is younger than 24 h: exit 0, stdout `<output> ?`, stderr `claude-usage: stale data (<reason>)`. 401/403/404, other 4xx, 3xx and a missing token always exit 1 and write no marker. Any transient failure writes `usage-<id>.fail` (0600, error text); for min(60, TTL) seconds no request is made: with a stale cache the stale output is printed (reason `<error> (backing off)`), without one exit 1 with `<error> (backing off)`. A future-dated marker is ignored.
**Output hygiene:** currency is limited to 3 uppercase letters, else USD; non-printable characters are replaced with `?`; percentages are clamped to 0–999; negative or ≥1e12 amounts give `Invalid response: unexpected field types`; error text is capped at 200 chars.
**Reason:** Community clients report persistent 429s with frequent polling and cache for about 5 min; this is not an Anthropic contract. The 300 s default is a judgement call modelled on those clients. A stale value marked `?` beats an error for a status widget; auth errors must stay visible, so they never fall back.

## `claude-usage`: behaviour changes versus the original script — 2026-11-30
**Decision:** `extra_usage` with `is_enabled:false` or null fields falls through to the 5h/7d windows; a non-object `extra_usage` exits 1 as `Invalid response`; stale output is exit 0 with a trailing ` ?` plus a stderr reason.
**Reason:** The original crashed on null fields and printed `$0.00/$0` for a disabled `extra_usage`; seen live (2026-11-30): `extra_usage` present with `is_enabled: false` and null `monthly_limit`/`used_credits`, which would have crashed the original with `None / 100`; stale data beats an error for a status widget.

## `claude-usage`: utilization is a 0–100 percentage — 2026-11-30
**Decision:** `five_hour.utilization` and `seven_day.utilization` are rendered as given (rounded, `%`), not multiplied by 100 (earlier versions did).
**Reason:** CONFIRMED against a live response of this account (2026-11-30: `five_hour.utilization: 31.0`, `seven_day.utilization: 16.0`, cross-checked with `limits[].percent` 31 / 16); community client fixtures are secondary evidence.

## Tests consolidated in `ai/tests/` — 2026-11-29
**Decision:** All self-tests live in `ai/tests/{bin,lib,hooks}` (shared `lib.sh`), mirroring the source layout; `ai/check.sh` runs them. Partly superseded 2026-12-01: tests of the root `scripts/*` moved to `tests/scripts/` (see "Tests of root `scripts/*`").
**Reason:** Tests were scattered under `ai/bin/tests`, `ai/lib/tests` and `config/claude/tests`; one tree is easier to find and run.

## Docs split by audience — 2026-11-29
**Decision:** `ai/GETTING-STARTED.md` serves people who use the setup (tools, install, `ai-doctor`, local extension); `ai/CONTRIBUTION.md` serves people who change the repo (layout, skills, agents, helpers, tests, checks, budgets, commit and review rules). Both have `static-checks.sh` caps (`GETTING_MAX_*`, `CONTRIB_MAX_*`), and `docs:CONTRIBUTION.md` checks the quoted caps.
**Reason:** One guide mixed install steps with lint, eval and budget rules, so users read contributor detail and contributors missed it. The nitpick field checks F-1 to F-3 remain here only; the checkbox copy in the guide was dropped.
**Rejected alternatives:** one file with two parts (the 5.5 KB guide cap would grow); merging into `ai/README.md` (D9: it would duplicate the reference).

## coding-standards split: core + stack packs — 2026-11-29
**Decision:** `coding-standards/SKILL.md` is a stack-neutral core (R4, R5, R7, R8, R12–R15, STOP gate); stack rules live in `references/stack-{jvm,node,go,rust}.md` (R1–R3, R6, `<id>-cs-<n>`); old R9 → `jvm-cs-1`, R10 → `jvm-cs-2`, R11 → `jvm-cs-3`. `reference.md` and `examples.md` are deleted. A root `CODING-STANDARDS.md` overrides it (template `references/project-override.example.md`). `coder` picks packs with `ai-stack --files`; the router table in `SKILL.md` must equal `ai-stack --table` (`lint-ai.py` `cs-router-table`). `nitpick` shares only the rule IDs, no files. Source in a language without a pack (python, bash, C#) gets the core rules only; docs, config and IaC subtasks load nothing. coding-standards packs are exempt from the nitpick pack cap (≤55 lines / ≤3.2 KB) and have their own lint cap (≤80 lines / ≤4.5 KB, `cs-pack-size`).
**Reason:** One Java-centric skill loaded rules that did not apply to TS/Go/Rust and docs-only subtasks; per-stack packs cut the loaded text, and the override file makes limits and opt-outs explicit instead of ad hoc.
**Rejected alternatives:** keeping `reference.md`/`examples.md` (loaded in full, stack-mixed); sharing files with `nitpick` (different loading and budget rules).

## Missing acceptance criterion is Important (Q10) — 2026-11-29
**Decision:** In `nitpick` Pass 1, a planned item or acceptance criterion with no implementation is Important, `PROVEN (static)` by citing the plan item (`pass-1-quick-checks.md`).
**Reason:** The missing item is visible in the plan text, so it is provable without a repro, but it is a gap rather than a production defect, so not Critical.

## Optional nitpick node/go/rust packs skipped — 2026-11-29
**Decision:** No `nitpick` `stack-node.md`, `stack-go.md` or `stack-rust.md` was added (only `stack-jvm.md`); the coding-standards packs are separate and exist.
**Reason:** A node pack would invalidate the scenarios `node-decoy`, `mono(a)` and `core`, whose answer keys expect `stack: none`, and `score-mechanical.sh` / `review-format.sh` know only `jvm|none`.
**Prerequisites if revisited:** teach both scripts `<id> (<build file>)`; update the three `truth.md` files; add `stack-node.md` (≤55 lines / ≤3.2 KB), a router row and a `node-fire` scenario; set `SKILL_DIR_FILE_COUNT=10`; gate commands `run-gate.sh node-fire jvm-maven` and `run-gate.sh node-fire node-decoy`.

## Reduced eval gate and gate command (Q4) — 2026-11-29
**Decision:** For wording changes the gate is `bash ai/evals/nitpick/run-gate.sh <scenario…>`: arm B only, 1 repeat, both tools. Pass: the fire scenario fires, no new unmatched Important/Critical, decoys stay quiet, token ratio ≤1.15. It is user-run (costs tokens), never part of `check.sh`; on failure roll back with no re-wording loop. The full gate (2 of 3 fire, 3 of 3 quiet, A/B tokens) stays for structural changes. Usage text: `ai/CONTRIBUTION.md` section 6.
**Reason:** Cost; earlier reduced runs (see the write-path section) set the precedent.

## PROVE split and lazy-loaded formats — 2026-11-29
**Decision:** `nitpick` PROVE is `references/prove-core.md` (always) and `prove-exec.md` (only with a Critical candidate); the skill dir holds 8 files besides `SKILL.md` (9 in total). The conductor loads the `orchestration` skill and reads its `PR-PROVING-FORMAT.md` (consent question and download guards) only on a `#### PR proving request` block; the documenter keeps the report skeleton inline and reads `DOCUMENTER-FORMAT.md` per section (Q5) for the heavy templates, falling back to existing entries when the read is rejected.
**Reason:** Non-critical reviews and runs without PR proving or doc writing no longer load that text; budgets and load sums are checked by `static-checks.sh`.

## Eval corpora outside skill dirs; description caps; hook matcher — 2026-11-29
**Decision:** `pr-review` evals moved to `ai/evals/pr-review/`; `lint-ai.py` FAILs on an `evals/` dir in a skill dir, `R-NN` ids in `ai/skills`, and descriptions over 300 chars (skill) or 350 (agent). The Claude file-protection hook matcher is `Read|Edit|Write|Grep|Glob|Bash|NotebookEdit|MultiEdit`. `config/claude/CLAUDE.md` starts with the same text as `ai/rules/global.md`.
**Reason:** Skill listings must not expose ground truth; caps keep routing text short; NotebookEdit, MultiEdit and search tools could otherwise bypass the protected-name check; `CLAUDE.md` mirrors the global rules so Claude Code sessions follow the same instructions.

## Tests of root `scripts/*` live in `tests/scripts/` — 2026-12-01
**Decision:** Tests of the root `scripts/*` commands (`claude-usage`, `jdt-ls`, `typescript-ls`, `zoom-update`) live in root `tests/scripts/`; the shared helper stays `ai/tests/lib.sh` and the tests source it. `ai/tests/` keeps tests for code inside `ai/` (`bin`, `lib`, installers) and, by user decision, the hook tests for `config/claude/` (`ai/tests/hooks/`). `ai/check.sh` runs both trees (`tests/*/test-*.sh` is globbed next to `ai/tests/{bin,lib/*,hooks}`).
**Reason:** The `scripts/` commands are repo-level, not part of `ai/`, so their tests did not belong under `ai/tests/lib/`; the old path `ai/tests/lib/scripts/` implied a non-existent `ai/lib/scripts/`. Partly supersedes "Tests consolidated in `ai/tests/`".
**Rejected alternatives:** a full mirror of the repo under root `tests/` (mostly empty dirs; would reverse the 2026-11-29 consolidation); moving the hook tests (they belong to the AI setup; churn without gain); a second `tests/lib.sh` (duplicate helpers).

## scout, dispatcher, deployer on Haiku 5.5 `high` — 2026-12-02
**Decision:** `scout`, `dispatcher` and `deployer` use `claude-agent/haiku#high` (user decision 2026-12-02; the deployer "for now"). All other agents are unchanged: conductor, analyst, coder, infra, documenter on Sonnet 5.5 `medium`; reviewer on Sonnet 5.5 `high`; architect on Opus 5.5 `high`. Models are aliases, no pinned id: on Bedrock/Vertex `haiku` may still resolve to Haiku 4.5; Claude Code reportedly resolves it to 5.5 on the Anthropic API from v2.1.293 (reported by Anthropic, docs/launch post, 2026-12). `lint-ai.py` and `gen_claude_agents.py` accept `haiku` (the generator emits `model: haiku`). Two prompt lines reinforce verification: deployer ("Run every configured check and quote its output (last relevant lines or counts) in the report. A check with no configured command is `SKIPPED (<reason>)`; a configured check you did not run is not PASS, it is an unexpected skip."; report template Build/Tests `PASS / FAIL / SKIPPED (<reason>)`; verdict "ALL CHECKS PASS" only with no FAIL and no unexpected skip) and dispatcher ("After writing, run `ai-pipeline tasks-lint <feature-name>` and fix every FAIL before reporting; if the command is missing or prints `WARN tasks-lint skipped` (python3 absent, exit 0), say so in the report — not a clean lint.").
**Reason:** Lower cost and latency for narrow, mostly mechanical roles: search and report (scout), strict task YAML checked by `ai-pipeline tasks-lint` (dispatcher), git/PR mechanics (deployer). Reported by Anthropic (docs/launch post, 2026-12): Haiku 5.5 is positioned for narrowly scoped subagent work; Terminal-Bench 4.0: Haiku 5.5 39.2% vs Sonnet 5.5 70.6%, so coding, review and planning stay on larger models. Also reported by Anthropic (prompting guide, 2026-12): at low/medium effort Haiku can stop early and report work done without verifying, hence `high` plus the two prompt lines.
**Risks / unverified:**
- No per-model quality eval exists for scout, dispatcher or deployer (only the reviewer n=1 Haiku run, see the nitpick eval results).
- Scout misses are silent (an unlisted file never reaches the architect; see "Port from the older machine copy").
- Scout: `scout.md` says to "use the actual current timestamp" for its report filename but has no clock/`ai-pipeline paths` rule; the conductor normally passes the exact path (orchestration skill), otherwise a Haiku scout may invent a timestamp. Unverified that the dispatch prompt always passes it.
- The deployer committed past a failing check on Sonnet once (2026-11-30; observed in this session, on Sonnet: first claude-usage commit, it committed after a failing first `ai/check.sh` run instead of stopping to report); its move to Haiku is explicitly "for now". Revisit after observing failures.
- Not tested live: whether the `claude-agent` provider exposes a `haiku` alias, whether Claude Code accepts `effort` on Haiku, whether the alias resolves to 5.5.

**Rejected alternatives:** Haiku for documenter (rejected earlier, see "Port from the older machine copy"), analyst (web research and synthesis), coder, infra, reviewer, architect, conductor (agentic coding, review and planning stay on Sonnet/Opus); full pinned id `claude-haiku-5-5` (the generator emits aliases only). Superseded 2026-12-10 for the documenter only (now `claude-agent/haiku#high`), see "Short Tier 2; documenter on Haiku 5.5".

## Short Tier 2; documenter on Haiku 5.5 — 2026-12-10
**Decision:** Tier 2 is conductor → (`scout` / `analyst` only if needed, inline answer, no report file) → `coder` / `infra` → done: no `orchestration` load, no approval gates, no automatic `documenter`, `reviewer` or `deployer`. A `security` review is offered for security-sensitive changes, `documenter` if new user-facing surface is reported. Tier 1 implementation routes end the same way (the "always dispatch documenter" rule is gone). The implementer checklist gate still applies: a report without the `impl-protocol` Step 6 checklist is re-dispatched. Tier 3 and the PLAN route are unchanged. `documenter` uses `claude-agent/haiku#high` (user decision).
**Reason:** Cost; two measured small runs would have been about 27–31% cheaper without the review, document and deploy agents. The implementer already runs linters and tests via `impl-protocol`. The documenter runs at `high` because Haiku at low/medium effort can report work as done without verifying (see "scout, dispatcher, deployer on Haiku 5.5 `high`").
**Trade-off:** Small changes are no longer reviewed by default; the user can always ask for a review. Haiku is not evaluated for the documenter role.

## Global review rules moved out of repo — 2026-12-11
**Decision:** `ai/review-rules.md` is no longer part of this repo. Installers do not link `~/.config/ai/review-rules.md`; the user symlinks it to their own rules file. `ai-doctor` WARNs (never FAILs) when the link is missing or dangling.
**Reason:** Personal rules do not belong in a shared dotfiles repo; an existing link is left untouched by installers.
**Trade-off:** `nitpick` Pass 4 skips global rules until the link exists.
