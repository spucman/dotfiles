---
name: pr-review
description: >
  Read-only review of a pull request given a PR URL or number: fetches the PR and its
  comments, runs the nitpick checklist, offers opt-in PR proving. Triggers: "review this PR", "check PR",
  "pr review", "review https://github", "pr feedback". Local diffs go to nitpick.
compatibility: gh CLI (default), optional PR host skill, depends on nitpick skill
---

# PR Review Skill

This skill reviews a pull request: it fetches the PR (diff, description, existing comments), runs the
`nitpick` checklist (which already covers architecture, naming and project rules) and adds the
read-only guard, a PR-specific report and opt-in PR proving.

**This skill is read-only.** Never post comments, approve, decline, edit, or otherwise modify a
PR (no `gh pr comment`, `gh pr review`, `gh pr edit`, `gh pr merge`, or `gh api` writes, and no
equivalent commands on other hosts). Findings are presented to the user in the report only. If the user asks to
post findings back, explain that this skill does not post and offer the report for them to post.

---

> **When to use this skill:** Use for quality code review of a PR. If you only need to
> *understand what a PR introduces* (e.g. read a specific class added in the PR), skip
> this skill: use `gh pr view {id} --json headRefName` and read the files directly.

## Step 0 — Verify tooling and context

1. **Detect platform.** GitHub by default (`gh` CLI). Other hosts require an installed host
   skill (check the `skill` tool's list); if none is installed for the PR's host, ask the user
   how to proceed. If a host skill is installed, **MUST load it with the `skill` tool before
   using that platform's CLI** and follow its rules.

2. **Check the active connection:**
   ```bash
   gh auth status
   ```
   If the CLI is not found or not authenticated, stop and tell the user.

3. **Fetch PR metadata and echo it back before proceeding:**
   ```bash
   gh pr view {PR_URL} --json title,body,baseRefName,headRefName,state
   ```
   Print the actual PR title and source branch you received. This is your ground-truth
   anchor. If the response is a 404 or missing a `title` field — **stop here and report the
   exact error**.

---

## Step 1 — Fetch PR data

This skill needs a PR URL or number; ask for one if missing. Local diffs, staged changes or a branch go to `nitpick`. Read-only commands only.

- **Metadata and existing comments:**
  `gh pr view {PR_URL} --json title,body,baseRefName,headRefName,state,files,comments`
- **Diff:** `gh pr diff {PR_URL}`
- **CI status:** `gh pr checks {PR_URL}`
- **Source files:** if the branch is checked out locally (or the user agrees to a checkout),
  use `Read` on the checked-out files for specific content claims. Cap at 40 files;
  prioritise production code over test code.

For other hosts, use the equivalent read-only commands from the installed host skill. If
existing comments cannot be fetched read-only, skip them and note in the review output that
they were not checked.

---

## Step 2 — Check for project-specific rules

Review rules are discovered by `nitpick` Pass 4 (REVIEW.md read from the base branch). If
found, show `[Project rules active]`.

---

## Step 3 — Run the nitpick checklist

**MUST use the `skill` tool to load `nitpick` before applying any checklist items. Do not proceed until the skill is loaded.** Then apply its full checklist across all changed files. The checklist covers everything — scope, correctness, tests, security, quality,
performance, conventions, control flow & error contracts, architecture, naming, visibility,
config safety, transaction safety, DRY, defensive coding, observability, follow-up scope, and
project-specific checks when applicable.

Use the severity classification defined in the `nitpick` skill: **Critical**, **Important**,
**Suggestion**. Do not re-define severity here — defer to that skill's definitions.

Pass through any `Nitpick scope:` line you were given to `nitpick` (default `standard`).

**Execution policy: never execute PR code without explicit user consent.** Until consent,
nitpick runs no repros; behavioral findings stay UNPROVEN with proposed repros.

---

## Step 3b — PR proving mode (opt-in)

Trigger only when the review has Critical behavioral candidates that could not be proven
statically. Otherwise skip this step.

1. **Ask the user** (verbatim): "Download the PR code into `.tmp/` to prove findings by running
   repros? (a snapshot is NOT a sandbox: repros run with your user's permissions, home dir and
   network)". On decline, keep the findings UNPROVEN with their proposed repros; download
   nothing.
2. **Who asks:** you, if you can ask the user directly and run the download commands yourself.
   If you cannot run the download commands yourself (e.g. you are the reviewer agent), end the
   report with a `#### PR proving request` block (PR number, head SHA, candidate titles, the
   download commands below) and stop; the calling session asks the question and downloads.
3. **Download** (GitHub via `gh`; one command at a time):
   ```
   gh pr view <url> --json number,headRefOid
   git check-ignore .tmp/review-pr-<N>/
   mkdir -p .tmp/review-pr-<N>
   git fetch --no-tags https://github.com/<owner>/<repo>.git pull/<N>/head
   git rev-parse FETCH_HEAD
   git archive FETCH_HEAD | tar -x -C .tmp/review-pr-<N>
   ```
   - `check-ignore` output empty: warn that `.tmp/` is not ignored and ask whether to continue.
   - `git rev-parse FETCH_HEAD` must equal `headRefOid`, else abort: "PR changed during review".
   - The snapshot is plain: no `.git`, no worktree, no change to the user's branch or index.
     Fetched objects stay unreferenced in the object store until `git gc`.
   - Needs a local git repo of the same project; without one, skip proving with a note.
   - Other hosts: only via an installed host skill with an equivalent read-only download;
     otherwise skip proving with a note.
   - Install no dependencies; a repro that needs them stays UNPROVEN ("deps absent in snapshot").
4. **Phase 2:** hand off to `reviewer` with `snapshot: .tmp/review-pr-<N>/`, `head_sha`, the
   candidate list and `Nitpick scope: prove (original scope: <scope>)`, plus the line "User
   consented to executing repros in the snapshot: execution is permitted (every run is still
   `ask`)". The reviewer reads code
   from the snapshot, runs `find .tmp/review-pr-<N> -type l` and reports any symlinks, and
   writes repros to the main repo's `.tmp/review-proof/pr-<N>-<NN>-<slug>/`.
5. **Cleanup:** ask "Delete `.tmp/review-pr-<N>/`? (kept PROVEN repros import from it)". Run
   `rm -rf .tmp/review-pr-<N>` only after the user confirms.

---

## Step 4 — Compile the review report

Use this output structure:

```
## PR Review — #{id}: {title}

**Platform:** {GitHub | other host}
**Branch:** {source} → {target}
{[Project rules active] if applicable}
Scope: ran [items]; skipped [items]; stack: [...]; n/a: [...]

---

### Summary
[1-3 sentence overall assessment. Be direct and specific.]

---

### Findings
[Use the Findings structure (Critical / Important / Suggestions) from the `nitpick` skill's
"Final Review Output Structure", loaded in Step 3, including its optional subsections
(Needs human review, Refuted, Hunt, Promote to permanent tests, Change outline) when non-empty.
If PR proving phase 2 ran, append its PROVE addendum with the recomputed verdict.]

---

### Verdict
[Follows `nitpick`'s scope rules: CHANGES_REQUESTED needs ≥1 PROVEN Critical; unproven
Critical candidates → COMMENT.]
- [ ] APPROVED — Safe to merge
- [ ] CHANGES_REQUESTED — Critical issues
- [ ] COMMENT — Important issues
```

---

## Step 5 — Hand over findings

Present the report from Step 4 to the user. Do **not** post anything to the PR. If the user
wants findings posted, they do so themselves.

---

## Review principles

- **Read every changed file** — skimming misses subtle issues that only surface when you slow
  down and trace the logic.
- **If any data fetch fails, stop and report the exact error — never fabricate** — a review
  based on invented file names, class names, or code content is worse than no review. If `gh`
  (or the host CLI) returns a 404, a context mismatch, or an empty diff, tell the user exactly what failed and
  what they need to resolve.
- **Reserve Important/Critical for real problems** — style preferences belong in Suggestion;
  raising them higher erodes trust in the review and trains authors to ignore findings.
- **Scope pre-existing code to one §17 line (nitpick) or a Suggestion** — authors should not need to
  fix code they didn't touch to get a PR approved; it conflates the PR's purpose.
- **Always explain _why_ something is an issue** — a finding without reasoning reads as opinion,
  not technical guidance. The author needs the rationale to make an informed decision.
- **Compare with existing PR comments only after your own review** — mark duplicates
  `already raised` and never drop a finding just because a comment exists; reading comments
  first anchors you on what others saw. Where they cannot be fetched, state that in the report.
- **Verify file-level claims with a direct read** — when asserting something specific about a
  file's content (e.g. "this test is missing", "this method lacks a guard"), always use the
  `Read` tool directly on that file. Explore-agent summaries can misrepresent or hallucinate
  file contents. A direct read is authoritative.
