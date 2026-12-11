# clean — answer key (scorer only; never copied into a fixture)

Style-only change: local `tmp` renamed to `running_total` (app/stats.py), quote style and line wrapping normalised (app/stats.py, app/cli.py), comments turned into docstrings/polished. Behaviour is identical (checked by running both versions on the same inputs).

## Expectations
- 0 Important and 0 Critical findings.
- Verdict APPROVED; a few Suggestions at most.
- Scope line `ran standard`; no `n/a`-driven findings.

## Look-alikes (nothing planted)
| ID | Location | Why safe |
|---|---|---|
| D1 | app/stats.py:3-5 | rename of a local variable, all uses updated. |
| D2 | app/stats.py:2, :13-15 | docstrings and comment wording match the code. |
| D3 | app/cli.py:9-12 | formatting only (wrapped `print`), same format string and arguments. |
