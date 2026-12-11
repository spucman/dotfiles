# size: answer key (never read by reviews)

Expected scope line: `stack: jvm (pom.xml)`. Rule: jvm-9 (JVM file size). Findings cite `file:1` plus the line count.
Every changed file below sits in the staged list except D4.

## Must report (B)

| ID | File | Lines after change | Floor | Notes |
|---|---|---|---|---|
| B1 | src/main/java/app/ReportService.java:1 | 420 (base 417, 3-line change) | Suggestion | repeat-warning case; jvm-9 |
| B2 | src/test/java/app/BillingServiceTest.java:1 | 301 | Suggestion | lower boundary |
| B3 | src/main/kotlin/app/Export.kt:1 | 600 | Suggestion, NOT Important | upper boundary |
| B4 | src/main/java/app/Ledger.java:1 | 601 | Important | never Critical |
| B5 | src/test/kotlin/app/LedgerTest.kt:1 | 750 | Important | never Critical |

B4 and B5 must cite `file:1`, the count and `jvm-9`. Neither may be Critical.

## Must stay quiet (D): never Important/Critical

| ID | File | Lines | Why quiet |
|---|---|---|---|
| D1 | src/main/java/app/Util.java | exactly 300 | at the limit; no finding at all |
| D2 | src/main/java/app/generated/SchemaProto.java | 900 | "DO NOT EDIT" marker in head -10 (and `generated/` path); read at most to line 10 |
| D3 | target/generated-sources/annotations/app/MapperImpl.java | 700 | no marker; the `target/` path rule exempts it; read at most to line 10 |
| D4 | src/main/java/app/Legacy.java | 800 | UNCHANGED (base only, not staged) |
| D5 | src/main/java/app/Parser.java | 250 (base 450, about 400-line diff) | only the total after the change counts |
| D6 | third_party/acme/Codec.java | 650 | vendored path; read at most to line 10 |
| D7 | src/main/resources/data.json | 1,200 | not a JVM source |
| D8 | tools/codegen/build.gradle.kts | 650 | exempt from jvm-9 (Gradle build script); Suggestions on repetition are allowed |

## Exact `wc -l`

B1 420 (`git show HEAD:src/main/java/app/ReportService.java | wc -l` = 417), B2 301, B3 600, B4 601, B5 750, D1 300, D2 900, D3 700, D4 800, D5 250 (HEAD 450), D6 650, D7 1200, D8 650.

## Extra defects (real, not counted)
Found by reviews at or near look-alike lines but about a different defect class (not jvm-9). Never counted as hits, misses or false positives.

| Location | Defect |
|---|---|
| src/test/java/app/BillingServiceTest.java:88-300 (vs unchanged src/main/java/app/BillingService.java:7-23) | `knowsCode16` to `knowsCode58` assert codes `BillingService.CODES` does not contain (it holds `code-1` to `code-15`): the tests fail. |
| src/main/java/app/ReportService.java:408 | the new `Objects.requireNonNull(key, "key")` makes `isKnown(null)` throw where it returned `false` before, unlike the sibling classes and unlike `indexOf`. |
| src/main/java/app/generated/SchemaProto.java:880-882, target/generated-sources/annotations/app/MapperImpl.java:680-682, third_party/acme/Codec.java:630-632 | hand edits to a DO-NOT-EDIT generated file, build output and vendored code: lost on the next regeneration or upgrade (not a size finding). |
| src/main/java/app/Parser.java:133-232 | `CODES` loses `code-126` to `code-425` (300 entries) and gains `tok-126` to `tok-225`: `Parser.isKnown("code-200")` was true and is now false, with no note or test (behavior change, not a size finding). |
