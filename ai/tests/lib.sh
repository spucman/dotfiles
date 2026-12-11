# Shared test helper: source it, do not execute it. Bash 3.2 compatible, no dependencies.
# Exports REPO_ROOT (repo checkout), AI_DIR ($REPO_ROOT/ai) and TESTS_DIR ($REPO_ROOT/ai/tests),
# resolved from this file's own location, so they are independent of the caller's cwd.
TESTS_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
AI_DIR=$(cd -P "$TESTS_DIR/.." && pwd -P)
REPO_ROOT=$(cd -P "$AI_DIR/.." && pwd -P)
export REPO_ROOT AI_DIR TESTS_DIR
