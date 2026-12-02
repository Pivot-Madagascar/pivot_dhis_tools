#!/usr/bin/env bash
# Stop hook: run offline tests before Claude finishes, if Python/dependency files changed.
input=$(cat)

# Avoid an infinite loop: if Claude is already continuing because of this hook, let it stop.
if printf '%s' "$input" | python3 -c 'import sys,json; sys.exit(0 if json.load(sys.stdin).get("stop_hook_active") else 1)' 2>/dev/null; then
  exit 0
fi

cd "$CLAUDE_PROJECT_DIR" || exit 0

# Skip when no Python or dependency files have uncommitted changes.
if [ -z "$(git status --porcelain -- '*.py' pyproject.toml uv.lock)" ]; then
  exit 0
fi

if ! out=$(uv run pytest -m "not live" -q 2>&1); then
  echo "Offline tests are failing; fix them before finishing:" >&2
  printf '%s\n' "$out" | tail -n 40 >&2
  exit 2  # blocks the stop and sends stderr back to Claude
fi
exit 0
