#!/usr/bin/env bash
# One fresh-context review pass for the plan-first skill (Claude Code, no orchestration).
#
#   scripts/review.sh <persona> <change-id> <task-N|ship|spec> [base-ref-or-range]
#
# persona: code-reviewer | security-auditor | test-engineer | web-performance-auditor
#          | adversarial | spec-critic
# Writes changes/<change-id>/reviews/<persona>-<label>.md and prints the path.
# Exit 0 = report written. Non-zero = the pass did NOT run; record it as notRun.
set -euo pipefail

persona=${1:?persona: code-reviewer|security-auditor|test-engineer|web-performance-auditor|adversarial|spec-critic}
change=${2:?change id, e.g. add-dark-mode}
label=${3:?task-N (N = task number) | ship | spec}
base=${4:-HEAD~1}

root=$(git rev-parse --show-toplevel)
cd "$root"
skill=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
report="changes/$change/reviews/$persona-$label.md"
mkdir -p "changes/$change/reviews"

case $label in
  ship) gate="changes/$change/reviews/gates-ship.log" ;;
  spec) gate="" ;;
  task-*) gate="changes/$change/reviews/gates-$label.log" ;;
  *) echo "label must be task-N, ship or spec" >&2; exit 2 ;;
esac

case $persona in
  spec-critic) rubric="the A1-A6 rubric and spec-hole checks in $skill/references/spec.md (Phase 4)" ;;
  adversarial) rubric="all four persona tables in $skill/references/review.md" ;;
  *)           rubric="the '$persona' table in $skill/references/review.md" ;;
esac

prompt=$(mktemp)
trap 'rm -f "$prompt"' EXIT

{
  echo "Review only - do not edit files, do not commit, do not run the implementation."
  echo "Do not spawn reviewers or subagents of your own; recommend another pass in your report instead."
  echo "Repo: $root. Change: changes/$change/. Scope: $label. Diff: $base"
  if [ -n "$gate" ]; then
    echo "Gate log: $gate (header gates@<commit>). If its commit differs from the reviewed diff, or the log is missing, run the gate suite yourself and record that you did."
  else
    echo "No gate log for this pass: judge the artifacts, not the code."
  fi
  echo "Read $skill/SKILL.md first. You are the reviewer. Run $rubric. Read changes/$change/proposal.md, tasks.md, its delta specs, the living specs/<capability>/spec.md and docs/decision-log.md (active rows) first."
  echo "The header line reviewedBy must read: $persona (fresh context). You are a separate claude -p process with no chat history from the author - never write 'inline'."
  echo "Bias: disprove. Start from what the change claims and try to break it; approval is what survives, not the goal."
  echo "Each check = {subject, criterion, requirement, state: evaluated|notRun|notApplicable}. State is mandatory."
  echo "required + (failed or notRun) = BLOCK. optional finding = DEGRADE. notApplicable stays as a row."
  echo "A PASS check is one row, no prose. Prose only for findings. Do not stop at the first finding."
  echo "Write findings in ASD-STE100 Simplified Technical English: one idea per sentence, 20 words maximum per instruction, 25 per description, active voice, one term per concept, no hedging. Copy check IDs, states, verdicts, paths, identifiers and numbers verbatim."
  echo "No command runs longer than 60 s (timeout 60 / gtimeout 60; macOS has no timeout by default). Do not search outside the repo."
  echo "Print the report: header (reviewed: <diff@commit> | reviewedBy: <persona> | decisionLog: <row IDs> | recheckCondition), the rows, and the verdict PASS|DEGRADE|BLOCK. Printed text is the report; nothing else is captured."
} > "$prompt"

tmp=$(mktemp)
rc=0
# env -u CLAUDECODE: nested claude -p refuses to start otherwise
env -u CLAUDECODE claude -p "$(cat "$prompt")" \
  --model "${REVIEW_MODEL:-sonnet}" \
  --permission-mode dontAsk \
  --allowed-tools "Read" "Grep" "Glob" "Bash" \
  --disallowed-tools "Edit" "Write" "NotebookEdit" \
  --no-session-persistence \
  --output-format text > "$tmp" 2>"$tmp.err" || rc=$?

if [ "$rc" -eq 0 ] && [ -s "$tmp" ]; then
  mv "$tmp" "$report"
  rm -f "$tmp.err"
  echo "$report"
else
  echo "review FAILED (exit $rc): $persona $change $label - record as notRun, not PASS" >&2
  sed -n 1,20p "$tmp.err" >&2
  rm -f "$tmp" "$tmp.err"
  exit 1
fi
