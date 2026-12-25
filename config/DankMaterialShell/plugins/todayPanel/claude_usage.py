#!/usr/bin/env python3
"""Count Claude Code tokens per day from its session logs on this machine.

Prints JSON: {"days": [oldest, ..., today]}, seven local calendar days.
Counts input, cache writes and output. Cache reads are left out: every reply
re-reads the whole conversation, which would drown out everything else.
"""
import json
import os
import sys
from datetime import date, datetime, timedelta
from pathlib import Path

root = Path(os.environ.get("CLAUDE_CONFIG_DIR", Path.home() / ".claude")) / "projects"
if not root.is_dir():
    sys.exit()

today = date.today()
first = today - timedelta(days=6)
since = datetime.combine(first, datetime.min.time()).timestamp()

# A reply is logged once per content block, and again in resumed sessions, so count each id once.
replies = {}
for path in root.rglob("*.jsonl"):
    if path.stat().st_mtime < since:
        continue
    with path.open(encoding="utf-8", errors="replace") as lines:
        for line in lines:
            if '"usage"' not in line:
                continue
            try:
                entry = json.loads(line)
                message = entry["message"]
                usage = message["usage"]
                day = datetime.fromisoformat(entry["timestamp"].replace("Z", "+00:00")).astimezone().date()
                key = message["id"]
            except (ValueError, KeyError, TypeError):
                continue
            tokens = sum(usage.get(k) or 0 for k in ("input_tokens", "cache_creation_input_tokens", "output_tokens"))
            if day >= first and tokens >= replies.get(key, (day, 0))[1]:
                replies[key] = (day, tokens)

days = [0] * 7
for day, tokens in replies.values():
    if day <= today:
        days[(day - first).days] += tokens
print(json.dumps({"days": days}))
