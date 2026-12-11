# Prove Core

Turn behavioral claims into evidence. Only PROVEN findings may be Critical. Steps 4-8 (execution, labels, cleanup, promotion) are in [prove-exec.md](prove-exec.md): read it only when a Critical candidate exists.

## 1. Hunt (bounded)

- Run only if `pass-2` ran in this scope. Otherwise write one line: "Hunt skipped: pass-2 not in scope."
- Use only Pass 2's call-tracing output. Read no extra files.
- Derive at most 10 failure-mode hypotheses across: boundary input, error path, contract mismatch, concurrency.
- End each hypothesis in exactly one way:
  - becomes a finding (Critical candidate or Important behavioral finding)
  - refuted by quoted code
  - dropped: "no trigger constructible"
- List refuted and dropped ones, one line each, under `#### Refuted` or `#### Hunt`. Never pad to reach 10.

## 2. Classify

Classify every behavioral finding from all passes in scope, plus hunt results:
- Critical candidate → step 3; if it is `PROVEN (static)` it skips [prove-exec.md](prove-exec.md), otherwise continue there (steps 4-8).
- Important behavioral → write a failure scenario: trigger (input/state/timing) → wrong outcome, with `file:line`, reachable from a real caller. Do not execute.
- Style, naming, layering, missing-test, Suggestion → nothing.

## 3. Static proof

If the cited text itself is the defect (a secret, a criterion missing against the plan), label it `PROVEN (static)` and quote the text.
