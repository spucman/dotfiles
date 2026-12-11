# Pipeline State File

Write `.tmp/pipeline-state.yaml` after every completed stage gate:

```yaml
feature: auth-service-refactor
tier: 3
stage: EXECUTE
started: 2026-04-14T10:30:00Z
updated: 2026-04-14T11:15:00Z
branch: feature/PROJ-123-auth-refactor
base_commit: 3f9c2ab            # `git rev-parse HEAD` captured after branch confirmation, right before the first implementer dispatch; reviewer diffs from here
reports:                        # scout/analyst report paths
  - .tmp/reports/discover-scout-2026-04-14-103200.md
  - .tmp/reports/research-analyst-2026-04-14-103200.md
plan_ref: .tmp/plan/2026-04-14-auth.md
plan_research_rounds: 0         # PLAN research loop rounds used (max 2)
tasks_ref: .tmp/tasks/auth-service/tasks.yaml
stages_completed: [DISCOVER, PLAN, DIVIDE]
stages_pending:   [DOCUMENT, REVIEW, DELIVER]
```

`ai-pipeline init <feature>` creates the `.tmp/` dirs and prints `base_commit`; `ai-pipeline paths <agent>` prints the report name. If the command is missing, create the dirs and names by hand as above.

Update `stage`, `updated`, `stages_completed`, `stages_pending`, and any newly known `reports` / `plan_ref` / `tasks_ref` / `base_commit` on every write. Overwrite the file — do not append. Use `reports: []` before DISCOVER completes.

`base_commit` is captured once (it does not exist before EXECUTE starts).

`plan_research_rounds` is also written immediately after each PLAN research round completes (not only at stage gates), so a resume mid-PLAN sees the right value. The PLAN route has no state file; the counter stays in session context there.

Per-task execution status is NOT stored here — `tasks_ref` (`tasks.yaml`) is the source of truth.
