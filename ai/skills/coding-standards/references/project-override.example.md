# Coding Standards Override (example)

Template for authors; coding-standards reads `CODING-STANDARDS.md` in the repo root, not this file.

Copy the sections you need into your project's `CODING-STANDARDS.md`. Use `P-CS1…` IDs for additions. The project's `AGENTS.md` / `CLAUDE.md` still win over this file.

## Switch off or tune

- `R7: off`
- `R14: 100`
- `jvm-cs-2: off`

## Additions

- **P-CS1** — Every new REST handler has an OpenAPI annotation
- **P-CS2** — Money values use `BigDecimal`, never `double`
