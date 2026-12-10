#!/usr/bin/env bash
# Stop hook: append one line per session to claude.log: start time, model, session id.
# Runs after every reply but only writes the first time it sees a session.
# The model comes from the transcript because the hook input doesn't always include it.
input=$(cat)
err=$(printf '%s' "$input" | CLAUDE_LOG="$CLAUDE_PROJECT_DIR/.claude/model-use.log" python3 -c '
import json, os, sys
from datetime import datetime

data = json.load(sys.stdin)
session_id = data.get("session_id")
transcript = data.get("transcript_path")
log_path = os.environ["CLAUDE_LOG"]
if not session_id or not transcript or not os.path.exists(transcript):
    sys.exit(0)

if os.path.exists(log_path):
    with open(log_path) as f:
        if any(line.rstrip("\n").split("\t")[-1] == session_id for line in f):
            sys.exit(0)

start, model = None, "unknown"
with open(transcript) as f:
    for line in f:
        try:
            entry = json.loads(line)
        except ValueError:
            continue
        if start is None and entry.get("timestamp"):
            start = entry["timestamp"]
        if entry.get("type") == "assistant":
            model = (entry.get("message") or {}).get("model") or model

if start:
    start = datetime.fromisoformat(start.replace("Z", "+00:00")).astimezone().isoformat(timespec="seconds")
else:
    start = datetime.now().astimezone().isoformat(timespec="seconds")

with open(log_path, "a") as f:
    f.write(f"{start}\t{model}\t{session_id}\n")
' 2>&1 >/dev/null)
if [ -n "$err" ]; then
  printf '[%s] project=%s\n%s\n' "$(date -Iseconds)" "${CLAUDE_PROJECT_DIR:-unset}" "$err" >> "$HOME/.claude/hooks/log-model.err"
fi
exit 0
