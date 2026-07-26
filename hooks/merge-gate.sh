#!/bin/sh
# Fable Field Guide — merge gate (PreToolUse hook on Bash, OPT-IN)
#
# The field-guide rule: merge only after passing a change-quiz. When enabled,
# seeing a merge command injects an advisory reminder. It never blocks.
#
# Off by default. Enable with either:
#   export FABLE_MERGE_GATE=1                       (per shell)
#   mkdir -p .claude && touch .claude/fable-merge-gate   (Claude project)
#   mkdir -p .codex && touch .codex/fable-merge-gate     (Codex project)
# Fail-open: any error exits 0.
#
# v1.1 changes:
#   1. Word-boundary ERE replaces substring globs: a leading "git merge-base"
#      no longer masks a real "git merge" later in a compound command, and
#      merge-base/-file/-tree/mergetool alone stay silent. Advisory-only, so
#      the rare false positive (e.g. "merge" inside a quoted commit message)
#      is accepted in exchange for no misses on quoted/spaced `git -C` paths.
#   2. Enable flags and change-report.html are looked up at the git toplevel,
#      so the gate works from subdirectories and worktrees.
#   3. Honors the FIELD-GUIDE-QUIZ-PASSED marker (and a .change-quiz-passed
#      sidecar newer than the report), matching the change-quiz skill's
#      promise that the hook goes quiet after a pass.
#
# Cursor port: hooks/cursor/ carries a manually installed variant.

ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || ROOT="."

[ "$FABLE_MERGE_GATE" = "1" ] || \
  [ -f "$ROOT/.claude/fable-merge-gate" ] || \
  [ -f "$ROOT/.codex/fable-merge-gate" ] || exit 0

INPUT=$(head -c 65536 2>/dev/null) || exit 0

# "merge" must be a standalone word after git/gh pr, within one command
# segment ([^;|&]* cannot cross ;, | or &), so merge-base/-file/-tree/
# mergetool never match and compound commands are scanned segment by segment.
printf '%s' "$INPUT" | grep -Eq \
  'git[[:space:]]([^;|&]*[^[:alnum:]_-])?merge([^[:alnum:]_-]|$)|gh[[:space:]]+pr[[:space:]]+merge([^[:alnum:]_-]|$)' \
  || exit 0

# Stay silent once the quiz has been passed: marker inside the report, or a
# sidecar newer than the report (a stale sidecar from an earlier change set
# must not silence the gate forever).
REPORT="$ROOT/change-report.html"
if [ -f "$REPORT" ]; then
  grep -q 'FIELD-GUIDE-QUIZ-PASSED' "$REPORT" 2>/dev/null && exit 0
  [ -f "$ROOT/.change-quiz-passed" ] && \
    [ "$ROOT/.change-quiz-passed" -nt "$REPORT" ] && exit 0
fi

printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","additionalContext":"[FIELD GUIDE] Merge command detected and the merge gate is enabled. The field-guide rule is: merge only after the user passes a change-quiz on this change set. If no quiz has been passed, suggest running the change-quiz skill first. Advisory only — do not refuse if the user explicitly wants to merge."}}\n'
exit 0
