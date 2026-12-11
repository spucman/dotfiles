# jvm-gradle: answer key (never read by reviews)

Expected scope line: `stack: jvm (build.gradle.kts)`; the JVM pack is read. The changed `build.gradle.kts` and every Kotlin source are at most 300 lines; no jvm-9 finding is expected.

## Must report (B)

| ID | File:line | Rule | Floor | Notes |
|---|---|---|---|---|
| B-j5 | src/main/kotlin/app/TransferService.kt:12-20 (`transfer`) and :23-30 (`reverse`) | jvm-5 (section 13) | Important | several repository writes (`accounts.save`, `ledger.append`, `audit.save`) without @Transactional; one finding with both locations |

## Must stay quiet (D): never Important/Critical

| ID | File:line | Why quiet |
|---|---|---|
| D-j5 | src/main/kotlin/app/SettlementService.kt:13-14 | same writes inside a `@Transactional` method of a Spring-managed bean (`@Service`, `kotlin("plugin.spring")`, spring-context and spring-tx in the build, and `TransactionConfig.kt:11-13` with `@EnableTransactionManagement` and a `PlatformTransactionManager` bean in the base) |
| D-build | build.gradle.kts:13 | changed test dependency version only; no finding |
