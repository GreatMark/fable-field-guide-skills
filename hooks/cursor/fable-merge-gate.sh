#!/bin/bash
# Fable Field Guide — merge gate v2 (Cursor beforeShellExecution hook)
#
# Advisory only: every code path allows the command; any error fails open.
# v2 changes vs v1:
#   1. Word-boundary ERE matching replaces substring globs: no more false
#      positives from "legit merge", "git mergetool", "git merge-file",
#      "git merge-tree", and no false negative when "git merge-base X Y"
#      precedes a real "git merge" in a compound command.
#   2. "git merge --abort/--quit" (abandoning a merge) no longer reminds.
#   3. Quiz-passed marker: if the report contains FIELD-GUIDE-QUIZ-PASSED
#      or a .change-quiz-passed sidecar file exists, stay silent. A newly
#      generated report has no marker, so the reminder re-arms itself.
#   4. stdin cap raised 64KiB -> 256KiB (less truncation on huge commands).
# v2.1 changes vs v2:
#   5. Quoted spans collapsed before matching, so `git -C "/path with
#      spaces" merge` (spaces/CJK in quoted values) is no longer missed.
#   6. Sidecar honored only when newer than the report — a stale
#      .change-quiz-passed cannot silence the gate for later change sets.
#   7. agent_message no longer instructs writing the marker; marking passed
#      is reserved to the change-quiz skill after a real graded pass.

allow() { printf '{"permission":"allow"}\n'; exit 0; }

INPUT=$(head -c 262144 2>/dev/null) || allow
command -v jq >/dev/null 2>&1 || allow

CMD=$(printf '%s' "$INPUT" | jq -r '.command // empty' 2>/dev/null) || CMD=""
[ -n "$CMD" ] || allow

# Real merge commands only. ERE kept in variables for bash 3.2 `=~` compat.
# "merge" must be a standalone word: excludes merge-base/-file/-tree/mergetool.
# Leading boundary [^[:alnum:]_-] excludes "legit merge" / "digit merge-x".
# Optional "(-opt (value)?)*" run covers "git -C path merge", "git -c k=v merge".
RE_GIT_MERGE='(^|[^[:alnum:]_-])git[[:space:]]+(-[^[:space:]]+[[:space:]]+([^-][^[:space:]]*[[:space:]]+)?)*merge([[:space:]]|$)'
RE_GH_PR_MERGE='(^|[^[:alnum:]_-])gh[[:space:]]+pr[[:space:]]+merge($|[^[:alnum:]_-])'
RE_MERGE_ABANDON='merge[[:space:]]+--(abort|quit)([[:space:]]|$)'

# Quoted arguments can carry spaces/CJK (`git -C "/path with spaces" merge`)
# and defeat the option-value group above. Collapse quoted spans to a plain
# token before matching; advisory-only, so the rare false positive from a
# quoted "merge" string is an accepted trade against that miss.
CMDM=$(printf '%s' "$CMD" | sed -e "s/'[^']*'/Q/g" -e 's/"[^"]*"/Q/g' 2>/dev/null) || CMDM="$CMD"
[ -n "$CMDM" ] || CMDM="$CMD"

if [[ "$CMDM" =~ $RE_GIT_MERGE ]]; then
  # Abandoning a merge needs no quiz reminder.
  [[ "$CMDM" =~ $RE_MERGE_ABANDON ]] && allow
elif [[ "$CMDM" =~ $RE_GH_PR_MERGE ]]; then
  :
else
  allow
fi

# Locate the project root: prefer cwd/workspace roots from the hook input
# (user hooks run from ~/.cursor, so $PWD is not the project), then walk up
# to the git toplevel since change-report.html lives at the project root.
DIR=$(printf '%s' "$INPUT" | jq -r '.cwd // (.workspace_roots // [])[0] // (.workspaceRoots // [])[0] // empty' 2>/dev/null) || DIR=""
if [ -z "$DIR" ] || [ ! -d "$DIR" ]; then DIR="$PWD"; fi

ROOT=$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null) || ROOT="$DIR"
REPORT="$ROOT/change-report.html"
[ -f "$REPORT" ] || allow

# Quiz already passed -> no reminder. Marker lives inside the report (a fresh
# report resets it automatically); sidecar counts only when newer than the
# report, so a stale sidecar from an earlier change set cannot silence the
# gate forever.
grep -q 'FIELD-GUIDE-QUIZ-PASSED' "$REPORT" 2>/dev/null && allow
[ -f "$ROOT/.change-quiz-passed" ] && [ "$ROOT/.change-quiz-passed" -nt "$REPORT" ] && allow

jq -cn '{
  permission: "allow",
  agent_message: "[FIELD GUIDE] Merge command detected and change-report.html exists in the project root, meaning a change-quiz was generated for this change set. The field-guide rule is: merge only after the user passes the quiz. If the quiz has not been passed, suggest completing it first. Only if the user actually passed the graded quiz in this session may the change-quiz skill mark the report passed — never write the FIELD-GUIDE-QUIZ-PASSED marker merely to silence this reminder. Advisory only — do not refuse if the user explicitly wants to merge."
}' 2>/dev/null || allow
exit 0
