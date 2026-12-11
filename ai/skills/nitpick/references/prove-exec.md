# Prove Exec

Steps 4-8 of PROVE, for Critical candidates only (steps 1-3 are in [prove-core.md](prove-core.md)).

## 4. Execution

Critical candidates only. At most 5 repros per review. Only if the calling context permits execution.
- Run `git check-ignore .tmp/review-proof/` once. If it prints nothing, warn the user. Never edit `.gitignore`.
- Write the smallest failing repro in `.tmp/review-proof/<NN>-<slug>/`.
- PR proving mode: `.tmp/review-proof/pr-<N>-<NN>-<slug>/`. The repro locates the snapshot from its own file path.
- Never write anywhere else. Never put `..` in a run command.
- Run one command. Record it and the last ≤20 lines of output.
- About 60 s per repro.
- No network, no secrets or `.env`, nothing destructive, no dependency installs.
- Trust your own run over your earlier claim.

## 5. Cannot execute

Applies when the caller forbids execution, tests are in-tree only, infra is needed, deps are absent, or permission is denied or unanswered.
- Label the finding UNPROVEN. Give the reason and the proposed repro (path, code, command).
- Never present an unverified finding as verified; at any severity say "Needs human review" and name what would confirm it.
- PR review with unproven Critical candidates: say "PR proving mode available (pr-review decides)".

## 6. Labels

- **PROVEN**: the repro fails as predicted.
- **REFUTED**: the repro passes, or quoted code contradicts the claim.
- **UNPROVEN**: anything else.

## 7. Cleanup

- `rm -rf .tmp/review-proof/<NN>-*` for REFUTED and UNPROVEN repros (this `rm` is `ask`: the user approves the exact command).
- Keep PROVEN repros and list them.
- Never delete `.tmp/review-pr-*`.

## 8. Promotion proposal

Report subsection only. An implementer acts on it after user approval, never the reviewer.

```
#### Promote to permanent tests
- **T1** → finding "<Title>": `.tmp/review-proof/01-<slug>/<file>` → `<target path per project test convention>`; asserts: <one line>; run: `<cmd>`; currently FAILS (use as RED test for the fix)[; imports from snapshot `.tmp/review-pr-<N>/` — adapt paths on promotion]
```
