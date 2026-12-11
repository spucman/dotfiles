---
name: tdd
description: >
  Test-driven development enforcement. Load this skill when implementing code
  that requires tests. Enforces RED-GREEN-REFACTOR cycle. Includes rationalization
  tables to prevent skipping tests. Triggers: "write tests", "TDD", "test first",
  "test-driven", "implement with tests".
---

# Test-Driven Development (TDD)

This skill enforces strict TDD discipline. Every implementation agent MUST follow this process.

## The Iron Law

**NO PRODUCTION CODE WITHOUT A FAILING TEST FIRST.**

If you wrote production code before a test, you must:
1. Delete the production code
2. Write the test first
3. Watch it fail
4. Re-implement the production code

There are no exceptions.

## RED-GREEN-REFACTOR Cycle

### RED: Write a Failing Test
1. Write a test for the FIRST acceptance criterion
2. Run the test
3. Verify it FAILS for the RIGHT reason (not a syntax error or import issue)
4. If it passes without any production code change — the test is useless, rewrite it

### GREEN: Make It Pass
1. Write the MINIMUM code to make the test pass
2. Do not write more than what the test requires
3. Run the test — verify it passes
4. Run the full affected test suite — verify no regressions

### REFACTOR: Clean Up
1. Improve the code without changing behavior
2. Remove duplication
3. Improve naming
4. Run all tests — verify they still pass
5. Only refactor if there's a clear improvement
6. **Simplify tests**: once all tests are green, reduce duplication and improve readability in the test file(s) (shared fixtures, helpers, parameterized cases) without changing what they assert

### REPEAT
Move to the next acceptance criterion. Write the next failing test.

## Test Quality Standards

### Structure: Arrange-Act-Assert (AAA)
```
// Arrange: Set up test data and dependencies
const input = createTestInput();
const service = new MyService(mockDep);

// Act: Execute the behavior under test
const result = await service.process(input);

// Assert: Verify the outcome
expect(result.status).toBe('success');
expect(result.data).toEqual(expectedData);
```

### What to Test
- **Happy path**: Normal expected behavior
- **Edge cases**: Empty input, null, zero, max values, boundary conditions
- **Error cases**: Invalid input, missing data, network failures, timeouts
- **Security cases**: Injection, unauthorized access, malformed input

### What NOT to Test
- Third-party library internals
- Language/framework behavior
- Trivial getters/setters with no logic

## Rationalization Table

Your AI tendencies will push you to skip tests. Here's why each rationalization is wrong:

| Rationalization | Why It's Wrong |
|----------------|---------------|
| "This is too simple to test" | Simple code has edge cases. Tests document expected behavior. |
| "I'll add tests later" | You won't. And without tests, the implementer after you can't verify their changes. |
| "The test would just mirror the implementation" | Then you're testing the wrong thing. Test BEHAVIOR, not implementation. |
| "It works, I checked manually" | Manual checks don't survive code changes. Tests do. |
| "Writing tests is slow" | Debugging untested code is slower. Finding bugs in review is slower. |
| "The acceptance criteria don't mention tests" | TDD is the methodology, not an optional requirement. Every criterion gets a test. |

## Framework Detection

Detect the project's test framework and use it:

| Signal | Framework | Test Command |
|--------|-----------|-------------|
| `vitest.config.*` | Vitest | `npx vitest run` |
| `jest.config.*` or `"jest"` in package.json | Jest | `npx jest` |
| `*_test.go` | Go test | `go test ./...` |
| `pytest.ini` or `conftest.py` | pytest | `pytest` |
| `pom.xml` with junit | JUnit | `mvn test` |
| `Cargo.toml` | Cargo test | `cargo test` |
| `*.test.ts` / `*.spec.ts` (default) | Vitest or Jest | Check config |
| `build.gradle` with junit | JUnit | usually `./gradlew test`; check build file for other test tasks |

If no test framework is configured, note this in your status report as a concern.
