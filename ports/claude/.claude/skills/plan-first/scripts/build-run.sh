#!/usr/bin/env bash
# One implementer run for the plan-first skill (Claude Code, no orchestration).
#
#   scripts/build-run.sh <change-id> <run-number>
#
# Phase 5 (tasks.md) + Phase 6 (review gate) in a fresh process.
# Writes changes/<change-id>/reviews/build-stop-<N>.md. Exit 0 = stop report written.
# The implementer may edit files and run commands in this repo: run it only on a repo
# you would let a senior dev change.
set -euo pipefail

change=${1:?change id, e.g. add-dark-mode}
run=${2:?run number, e.g. 1}
root=$(git rev-parse --show-toplevel)
cd "$root"
skill=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
report="changes/$change/reviews/build-stop-$run.md"
mkdir -p "changes/$change/reviews"

[ -f "changes/$change/proposal.md" ] && [ -f "changes/$change/tasks.md" ] \
  || { echo "changes/$change/{proposal,tasks}.md not found - the change is not approved" >&2; exit 2; }

prompt=$(mktemp)
trap 'rm -f "$prompt"' EXIT

cat > "$prompt" <<EOF
Repo: $root. Change: changes/$change/ (approved). Run Phase 5 and Phase 6 of the plan-first
skill exactly. Read $skill/SKILL.md, then $skill/references/build.md and
$skill/references/review.md before you touch code.
State lives on disk: tasks.md checkboxes, proposal.md, delta specs, living specs/,
docs/decision-log.md, docs/adr/. Do not rely on chat history; do not rewrite the proposal's
Approach or Decisions; do not edit specs/.
Work tasks in order; run the gate suite in bash and write changes/$change/reviews/gates-task-<N>.log
per task (header gates@<commit>, counts pasted from the output); launch reviewers with
$skill/scripts/review.sh, one process per persona, and read every report before marking a task [x].
Run the Remediation Loop inside this session on BLOCK findings.
Stop and report at: a checkpoint due, a Discovered Task needing approval, cycle 2 ending in BLOCK
on the same task (escalation), cycle 3 reached, a fix needing work outside the change / a leaked
secret / an irreversible operation, or the last task [x]. Say which, and what you need.
KEY decisions you surface are proposals: the coordinator logs them only after user acceptance.
The printed text is the stop report; write it to $report.
EOF

tmp=$(mktemp)
rc=0
env -u CLAUDECODE claude -p "$(cat "$prompt")" \
  --model "${IMPLEMENT_MODEL:-sonnet}" \
  --permission-mode acceptEdits \
  --allowed-tools "Read" "Write" "Edit" "Grep" "Glob" "Bash" \
  --output-format text > "$tmp" 2>"$tmp.err" || rc=$?

if [ "$rc" -eq 0 ] && [ -s "$tmp" ]; then
  mv "$tmp" "$report"
  rm -f "$tmp.err"
  echo "$report"
else
  echo "build run FAILED (exit $rc): $change run $run - read tasks.md and the gate logs, no blind respawn" >&2
  sed -n 1,20p "$tmp.err" >&2
  rm -f "$tmp" "$tmp.err"
  exit 1
fi
