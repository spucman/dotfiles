# Coding standards pack — JVM (Java + Kotlin)

Applies to `.java`, `.kt`, `.kts`, `.groovy`. Core rules (R4, R5, R7, R8, R12–R15) are in `SKILL.md`. A checkstyle/spotless/ktlint/`.editorconfig` rule makes the matching rule BY TOOL.

- **R1** — Multi-line: 2+ params or a line over the R14 limit → one arg per line, closing `)` on its own line, `{` after `)`. Continuation indent follows the formatter config (default 4).
- **R2** — Naming: files and classes PascalCase; methods and variables camelCase; constants UPPER_SNAKE_CASE; packages lowercase.
- **R3** — Field order in DTOs, entities, records and Kotlin data classes (constructor order = field order): identity → foreign keys → business → status → audit (`createdAt`, `updatedAt`, …). Insert a new field in its section, not at the end; match 2–3 sibling DTOs; shared fields keep one position.
- **R6** — Imports: formatter order (static last unless configured), no wildcard imports unless the project uses them.
- **jvm-cs-1** — Log context: where the project uses a scoped logging context (MDC or its helper), set it with the auto-closing helper (try-with-resources) in per-entity loops; always set the primary entity key; take keys from the project's existing set; nest scopes (outer group, inner entity) but never re-add a key an outer scope set. Review counterpart: nitpick jvm-8.
- **jvm-cs-2** — Factories: a record or class with 5+ fields whose callers pass predictable null subsets gets named static factory methods. Review counterpart: nitpick jvm-7.
- **jvm-cs-3** — Overloads: a param that is almost always `null` at call sites gets an overload supplying the default. N/A for Kotlin (use default arguments).

R1:

```java
// BAD
TestClass.testMethod(SampleResolver.resolve(SampleConfig.class), SOME_NAME);
// GOOD
TestClass.testMethod(
    SampleResolver.resolve(SampleConfig.class),
    SOME_NAME
);
```

```java
public SampleService(
    SampleScheduler scheduler,
    SampleDao sampleDao
) {
    this.scheduler = scheduler;
    this.sampleDao = sampleDao;
}

throw new SampleException(
    firstKey + " or " + SECOND_KEY + " missing for " + someName
);
// lambda that wraps
.orElseThrow(() ->
    new SampleException(
        firstKey + " or " + SECOND_KEY + " missing for " + someName
    )
);
```

jvm-cs-1 (`SampleContext` stands for the project's helper, `ContextKeys` for its keys):

```java
try (var outer = new SampleContext()) {
    outer.put(ContextKeys.GROUP_ID, groupId);
    for (var someId : someIds) {
        try (var context = new SampleContext()) {
            context.put(ContextKeys.SOME_ID, someId);
            LOGGER.info("Processing item");
        }
    }
}
// BAD: LOGGER.info("Processing item") inside the loop with no context
```

jvm-cs-2:

```java
// BAD
new SampleEntry(null, someId, null, null, "FIRST_LEVEL", action, 0, null);
// GOOD
public static SampleEntry forFirstLevel(String someId, String action) {
    return new SampleEntry(null, someId, null, null, SampleLevels.FIRST_LEVEL.getName(), action, 0, null);
}
public static SampleEntry forSecondLevel(String someId, String otherId, String action) { ... }
```

jvm-cs-3:

```java
// BAD: testMethod(key, values, target, null, token);
public Response testMethod(SampleKey key, SampleValues values, SampleTarget target, String token) {
    return testMethod(key, values, target, null, token);
}
```
