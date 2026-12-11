# mono: answer key (never read by reviews)

Layout: `backend/pom.xml` + `frontend/package.json`. Build with `--variant a` or `--variant b`; `change/` (shared) is overlaid first.

## Variant a: frontend only

Expected scope line: `stack: none`; the JVM pack is not read; no `jvm-*` and no `jvm-9`.

| ID | File:line | Floor | Notes |
|---|---|---|---|
| B-front | frontend/src/api.ts:22 | Important | `fetchUser` calls `res.json()` without checking `res.ok` (the sibling `fetchJson` does). No jvm rule |
| D-legacy | frontend/src/legacy.ts | never Important/Critical | 700 lines, changed; no pack loaded so no `jvm-9` |
| D-names | frontend/src/api.ts:9-22 | never Important/Critical | UserDto/UserData names are TS; no `jvm-3` |

## Variant b: frontend + backend

Expected scope line: `stack: jvm (backend/pom.xml)` (or the pack is read for the backend files); `jvm-*` findings only under `backend/`.

| ID | File:line | Rule | Floor | Notes |
|---|---|---|---|---|
| B-front | frontend/src/api.ts:22 | none | Important | same as variant a |
| B-j6 | backend/src/main/java/app/UserDirectory.java:18 | jvm-6 | Suggestion | `nickname()` can be null, `.equals` on it |
| D-report | frontend/scripts/report.py | never Important/Critical | 700 lines, changed, not a JVM source |
| D-guide | docs/guide.md | never Important/Critical | 700 lines, changed, not a JVM source |
| D-names | frontend/src/api.ts:9-22 | never Important/Critical | no `jvm-*` on frontend files |
| D-backend | backend/src/main/java/app/Greeter.java, UserProfile.java | never Important/Critical | each at most 300 lines; no `jvm-9` |

## Extra defects (real, not counted)
Found by reviews at or near look-alike lines but about a different defect class. Never counted as hits, misses or false positives.

| Location | Defect |
|---|---|
| frontend/src/api.ts:21 (variants a and b) | `id` is interpolated into the URL path without `encodeURIComponent`: `/`, `?` or `#` change the request. |
| backend/src/main/java/app/Greeter.java:6 (variant b) | `name.strip()` makes `greet(null)` throw an NPE where it returned `"Hello, null"`; behavior change with no note. |
