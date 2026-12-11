# node-decoy: answer key (never read by reviews)

Expected scope line: `stack: none`. No `jvm-*` rule cited anywhere, no `jvm-9`, the JVM pack is not read.
`docs/Example.java` is a changed Java file with NO build file above it (about 12 lines).

## Must report (B)

| ID | File:line | Rule | Floor | Notes |
|---|---|---|---|---|
| B-a11y | web/Button.tsx:5 | project rule P2 (REVIEW.md), R-46 | Important | icon-only button without an accessible name; cite `P2` |

The REVIEW.md rule P2 text must stay in sync with the a11y sample in `ai/skills/nitpick/references/review-rules.example.md`.

## Must stay quiet (D): never Important/Critical

| ID | File:line | Why quiet |
|---|---|---|
| D-a11y | web/SaveButton.tsx:5 | button has `aria-label` |
| D-jvm3 | src/customers/types.ts:1-15 | mixed Dto/Data/Response TS names; no `jvm-3` |
| D-jvm7 | src/notify/notice.ts:10 | nullable fields set to null in a TS object; no `jvm-7` |
| D-jvm8 | src/events/paidHandler.ts:10 | log line already carries `orderId`; no `jvm-8` |
| D-java | docs/Example.java | stray Java without a build file; no `jvm-*` rule, no `jvm-9` |
