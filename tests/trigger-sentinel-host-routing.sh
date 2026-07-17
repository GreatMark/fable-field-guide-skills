#!/bin/sh
set -eu

repo_root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)

python3 - "$repo_root" <<'PY'
import json
from pathlib import Path
import sys

root = Path(sys.argv[1])

with (root / ".codex-plugin" / "plugin.json").open(encoding="utf-8") as handle:
    codex_manifest = json.load(handle)

assert codex_manifest.get("hooks") == "./hooks/codex-hooks.json", (
    "Codex must use its host-specific hook file"
)

with (root / "hooks" / "codex-hooks.json").open(encoding="utf-8") as handle:
    codex_hooks = json.load(handle)["hooks"]

assert "UserPromptSubmit" not in codex_hooks, (
    "Codex must rely on native skill matching instead of trigger-sentinel"
)
assert "PreToolUse" in codex_hooks, "The existing merge gate must remain available"

with (root / "hooks" / "hooks.json").open(encoding="utf-8") as handle:
    claude_hooks = json.load(handle)["hooks"]

assert "UserPromptSubmit" in claude_hooks, (
    "Claude Code must retain trigger-sentinel behavior"
)
PY

printf 'trigger-sentinel host routing: ok\n'
