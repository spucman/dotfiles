# Review Rules (example)

Template for authors; nitpick does not read this file during reviews.

Copy the sections you need into your project's `REVIEW.md`. Rule line format: `- **G1** — <check> (default: Important)`. Use `P1…` IDs in project `REVIEW.md`.

May not disable evidence gating or read-only rules.

## Always check

- **G1** — Every new public endpoint has an authorization check (default: Important)
- **G2** — Database migrations are reversible (default: Important)
- **G7** — Every changed interactive control (button, link, input) has an accessible name: visible text, `aria-label` or `aria-labelledby` (default: Important)

## Do not report

- **G3** — Formatting issues already enforced by the project formatter
- **G4** — Missing docs on private helpers

## Severity overrides

- **G5** — Missing audit log on admin actions: Important → Suggestion
- **G6** — Raw SQL string concatenation: Important → Critical (still needs PROVEN)
