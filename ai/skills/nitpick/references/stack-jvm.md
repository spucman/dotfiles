# Stack pack — JVM

Applies to changed JVM source and build files; read only when detected (Maven and Gradle; Bazel, Ant and sbt are not). Cite `jvm-N`; merge with the refined neutral rule when both hit the same line (one finding per root cause).

- **jvm-1** — Flag a caller that expects a checked exception the callee no longer declares (or the reverse), or an unchecked exception that propagates unhandled — severity per Severity Classification — because contracts break silently.
- **jvm-2** — Flag a class exported from a module (`exports`, or `provides X with X` in `module-info.java`) without an interface when two or more implementations exist or substitutability matters (e.g. `CleanupService` + `DefaultCleanupService`) — Important; with a single implementation, at most Suggestion — because SPI-only interfaces add boilerplate.
- **jvm-3** — Flag mixed `*Dto`, `*Data` and `*Response` suffixes for the same kind of object within one area — Suggestion (taste) — because consistency helps.
- **jvm-4** — Flag test-only utilities (fakes, builders, helpers) under `src/main` — Important — because they ship in production.
- **jvm-5** — Flag a method with several `dao.*` or `repository.*` writes and no `@Transactional` boundary — Important; refines the neutral transaction rule (§13) — because failures leave partial state.
- **jvm-6** — Flag `a.equals(b)` where `a` can be null — Suggestion; use `Objects.equals(a, b)` — because it throws on null.
- **jvm-7** — Flag a constructor that callers invoke with explicit nulls for some use cases — Suggestion (taste); use named static factory methods — because nulls hide intent.
- **jvm-8** — Flag an event handler that does not put the primary identifier of its event (e.g. `entityId`, `environmentId`) into the MDC at entry — Suggestion (taste); §16 still reports log injection — because logs can't be correlated.
- **jvm-9** — Flag every changed JVM source file (`.java`, `.kt`, `.kts`, `.groovy`; classes and tests) whose total length after the change is over 300 lines — Suggestion; over 600 lines — Important (never Critical) — because large files are hard to navigate and usually hold several responsibilities; suggest a split by responsibility.
  Count only changed files (`ai-changes` gives `class` and `lines_after`), by total lines after the change (`wc -l`), an exception to changed-lines-only; cite `file:1` and the count, e.g. `(app/Ledger.java:1, 640 lines)`. Exempt generated sources (a "generated", "@generated" or "DO NOT EDIT" marker in the first 10 lines, `generated/`, `gen/`, `build/`, `target/`, `linguist-generated`), `vendor/`, `third_party/` and Gradle build scripts (`*.gradle`, `*.gradle.kts`, settings included; a non-Gradle `.kts` still counts); jvm-1…8 still apply to them.
