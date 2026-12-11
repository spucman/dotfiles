# Coding standards pack — Node (TypeScript + JavaScript)

Applies to `.ts`, `.tsx`, `.js`, `.jsx`, `.mjs`, `.cjs`, `.mts`, `.cts`. Core rules are in `SKILL.md`. An eslint/prettier/biome rule makes the matching rule BY TOOL.

- **R1** — Multi-line: 2+ params or a line over the R14 limit → one arg per line, closing bracket on its own line (prettier output wins).
- **R2** — Naming: files kebab-case unless the framework or component convention differs (e.g. `UserCard.tsx`); types, classes, enums and enum members PascalCase; functions, methods and variables camelCase; constants UPPER_SNAKE_CASE; interfaces without an `I` prefix (`UserRepository`).
- **R3** — DTO field order: identity → foreign keys → business → status → audit. Insert in the right section; match sibling DTOs.
- **R6** — Imports: built-in → external → internal, blank line between groups, alphabetical inside, no blank lines within a group; no deep `../../../` paths; use root-absolute imports where the project configures an alias or `baseUrl`.
- **node-cs-1** — Exports: prefer named exports over default exports, unless the framework requires a default export (e.g. Next.js pages).
- **node-cs-2** — No `console.log` in production code; use the project logger (R5).

R6:

```typescript
// BAD
import { SampleService } from '../../../services/sample';
import express from 'express';
import { readFile } from 'fs';
// GOOD
import { readFile } from 'fs';

import express from 'express';

import { SampleService } from 'src/services/sample-service';
```

R4/R5 in this stack:

```typescript
// BAD
try { run(); } catch (e) { /* ignore */ }
console.log('Processing item', someId);
// GOOD
throw new ValidationError(`Invalid value: ${value}`, { field: 'value' });
logger.info('Processing item', { someId, value });
```
