# Coding standards pack — Rust

Applies to `.rs`. Core rules are in `SKILL.md`. `rustfmt` and `clippy` win: R1, R6 and lints they enforce are BY TOOL (`rustfmt.toml`, `clippy.toml`).

- **R1** — Formatting is `rustfmt` output.
- **R2** — Naming: snake_case functions, variables, modules and files; CamelCase types and traits; SCREAMING_SNAKE_CASE constants.
- **R3** — N/A (no DTO field-order rule for Rust).
- **R6** — Imports: `rustfmt` sorts within a group of adjacent `use` lines but does not regroup them; group manually: `std`, external crates, `crate::`.
- **rust-cs-1** — Return `Result` and propagate with `?`; no `unwrap()` / `expect()` outside tests and proven invariants (state the invariant in a why-comment).
- **rust-cs-2** — Errors: library crates define typed errors with `thiserror`; binaries may use `anyhow` with `.context(...)`. Follow what the project already uses (`anyhow::Context` needs `use anyhow::Context;`).

```rust
// BAD
let cfg = read(path).unwrap();
// GOOD (binary, anyhow)
use anyhow::Context;
let cfg = read(path).with_context(|| format!("load config {path}"))?;
```
