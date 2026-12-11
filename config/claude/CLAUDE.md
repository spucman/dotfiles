- don't assume anything; ask only when uncertainty affects correctness (resolve from context first)
- if something behaves unexpectedly, stop and report it — don't silently work around it
- replies to the user: concise by default, no fluff, no politeness
- brevity must NOT remove evidence, commands, errors or diagnostics
- brevity applies to replies to the user, NOT to artifacts (reports, plans, task files)

## LSP tool usage
- `filePath` must always be a real, existing file for every LSP operation — never a directory (all operations reject directories with "Path is not a file").
- `workspaceSymbol` ignores `line`/`character` despite the schema requiring them — pass any known-existing file to anchor it, plus `query`.
- For nested TS/JS subprojects (npm project not at repo root), LSP resolves the workspace from cwd, not from `filePath` — `cd` into the subproject root first, or it fails with "Could not find a valid TypeScript installation" even if typescript is installed there.
