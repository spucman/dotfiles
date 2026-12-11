# Coding standards pack — Go

Applies to `.go`. Core rules are in `SKILL.md`. `gofmt` and `goimports` win: R1, R6 and layout are BY TOOL (`.golangci.yml` adds more).

- **R1** — Formatting is `gofmt` output; wrap long calls one arg per line with a trailing comma.
- **R2** — Naming: files snake_case; exported identifiers PascalCase, unexported camelCase; short receiver names; acronyms keep case (`ID`, `URL`); no `Get` prefix on getters.
- **R3** — N/A (no DTO field-order rule for Go).
- **R6** — Imports: `goimports` grouping (std, external, internal).
- **go-cs-1** — Wrap errors with context using `%w` (`fmt.Errorf("load config: %w", err)`); never compare error strings.
- **go-cs-2** — Declare sentinel errors as `var ErrX = errors.New(...)` and test with `errors.Is` / `errors.As`.

```go
// BAD
return errors.New("failed: " + err.Error())
// GOOD
return fmt.Errorf("load config %q: %w", path, err)

var ErrNotFound = errors.New("not found")
if errors.Is(err, ErrNotFound) { ... }
```
