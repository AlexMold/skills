#!/usr/bin/env bash
# port-to-claude.sh - install the plan-first skill into Claude Code.
#
#   bash port-to-claude.sh                 # source = this folder, dest = ~/.claude/skills/plan-first
#   bash port-to-claude.sh --dry-run       # build in a temp dir, run all checks, install nothing
#   bash port-to-claude.sh --force         # replace an existing install (old one is backed up)
#   bash port-to-claude.sh --dest DIR --commands DIR [--command-skill-path P] [SOURCE]
#
# Patches the pi-only runtime (agents CLI, pi models, ste-review path) into the
# claude -p equivalent and writes scripts/review.sh + scripts/build-run.sh.
# State stays in the repo (specs/, changes/, docs/) - nothing depends on a runtime.
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }

src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dest="$HOME/.claude/skills/plan-first"
cmddir="$HOME/.claude/commands"
cmdpath=""          # path the slash commands use at run time (default: $dest)
force=0
dry=0

while [ $# -gt 0 ]; do
  case $1 in
    --dry-run) dry=1 ;;
    --force)   force=1 ;;
    --dest)    dest=${2:?--dest needs a path}; shift ;;
    --commands) cmddir=${2:?--commands needs a path}; shift ;;
    --command-skill-path) cmdpath=${2:?--command-skill-path needs a path}; shift ;;
    -h|--help) sed -n '2,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) die "unknown flag: $1" ;;
    *)  src=$(cd "$1" && pwd) ;;
  esac
  shift
done

command -v python3 >/dev/null || die "python3 is required for the patch step"
[ -f "$src/SKILL.md" ] || die "no SKILL.md in $src"
for f in spec build ship review fix; do
  [ -f "$src/references/$f.md" ] || die "missing $src/references/$f.md"
done

[ -n "$cmdpath" ] || cmdpath=$dest
ts=$(date +%Y%m%d-%H%M%S)
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -R "$src"/. "$stage"/
rm -rf "$stage/scripts" "$stage/commands"
rm -f "$stage/port-to-claude.sh"

# --- 1. patch the pi-specific text into the Claude runtime -------------------
python3 - "$stage" <<'PY'
import pathlib, sys

root = pathlib.Path(sys.argv[1])

def edit(rel, pairs):
    p = root / rel
    s = p.read_text(encoding='utf-8')
    for anchor, repl in pairs:
        n = s.count(anchor)
        if n != 1:
            sys.exit(f'port aborted: anchor found {n} times (need 1) in {rel}:\n  {anchor[:70]!r}')
        s = s.replace(anchor, repl)
    p.write_text(s, encoding='utf-8')

def span(rel, start, end, repl):
    p = root / rel
    s = p.read_text(encoding='utf-8')
    i, j = s.find(start), s.find(end)
    if i < 0 or j <= i:
        sys.exit(f'port aborted: section anchors not found in {rel}: {start[:50]!r} .. {end[:50]!r}')
    p.write_text(s[:i] + repl + s[j:], encoding='utf-8')

edit('SKILL.md', [(
"""description: Spec-first development - analyze, frontier clarification rounds (general to specific), change in changes/ with a delta against the living spec in specs/, approval, implement with tests, review gates, converge, merge and archive, ADR for decisions.""",
"""description: Spec-first development - analyze, frontier clarification rounds (general to specific), change in changes/ with a delta against the living spec in specs/, approval, implement with tests, review gates, converge, merge and archive, ADR for decisions. Use for "plan-first", "/spec", "/build", "/ship-change", "/fix", or any non-trivial feature, refactor or fix that needs a written plan before code."""),
("""Cycle aligned with 2026 SoTA (user decisions 05-11-2026, research in `~/Downloads/research/ai-dev-workflow-2026.md`, `~/Downloads/research/osmani-agent-skills-vs-speckit.md` and `~/Downloads/research/ray-ai-round-vs-plan-first-2026-12-05.md`):
`specify → plan → implement → review → converge`. The human reviews the output of EVERY phase.
Artifacts live after the task: living spec in `specs/`, the change and its archive in `changes/`, decisions in `docs/decision-log.md` and `docs/adr/`.""",
"""Cycle aligned with 2026 SoTA: GitHub Spec Kit (specify → plan → tasks → implement → converge), Addy Osmani's agent-skills (review personas, ADR discipline, anti-rationalization), FPF (A.7 description vs system, A.21 review gates) and the OpenSpec-style `specs/` + `changes/` delta layout.
`specify → plan → implement → review → converge`. The human reviews the output of EVERY phase.
Artifacts live after the task: living spec in `specs/`, the change and its archive in `changes/`, decisions in `docs/decision-log.md` and `docs/adr/`.

Port note (Claude Code): reviewers and the implementer run as **fresh `claude -p` processes** via `scripts/review.sh` and `scripts/build-run.sh`; the Task tool may replace them. Nothing here depends on another agent runtime, a multiplexer or a registry."""),
("""- **Spawner kills**: every session you spawn is yours to close - `agents close --id <agent_id>` once its work is done AND its report is consumed; `agents reap` at the end of the run closes any leftover own children (registry-backed - no UUID hunting). Never before consumption: an unread report file is a lost finding. Children confirm their own children closed in their final report. Session logs on disk survive the close; the audit loses nothing.""",
"""- **Spawner kills**: every process you start is yours to collect - a `claude -p` run (or subagent) is done only when its report file exists AND you have read it. Never kill or discard before reading: an unread report is a lost finding. `scripts/review.sh` writes the report itself; a non-zero exit means the pass did NOT run and must be recorded as `notRun`, never as PASS."""),
("""| "The subagents didn't start, so inline mode it is" | An unconfirmed launch is not a fallback. Inspect the surface first; only a missing `agents` CLI justifies `reviewedBy: inline`. |""",
"""| "The reviewer didn't start, so inline mode it is" | A failed launch is not a fallback. Check the exit code and the report file; only a broken `claude` CLI justifies `reviewedBy: inline`, and the header must say so. |"""),
("""| "defaultModel is flash too, no need to pass model" | The default is PLAN flash-1017; the review decision names metered DeepSeek v4-flash. Omitting provider/model silently reverts the decision. |""",
"""| "The default model is fine for review too" | The review decision names the reviewer model (`REVIEW_MODEL`, default `sonnet`). Omitting `--model` silently reverts the decision. |"""),
("""| "The child is idle, I'll close it later" | Later never comes; idle children accumulate into dozens of live processes and stale tabs. Close after consumption, in the same turn. |""",
"""| "The reviewer is still running, I'll read it later" | Later never comes; the report file is the only truth. Collect and read in the same turn, then stop the process if it is stuck. |"""),
("""Other skills may reuse a part by path (precedent: the ste-review digest).""",
 """Other skills may reuse a part by path."""),
])

edit('references/review.md', [(
"""Findings are written to the STE output standard (`~/.pi/agent/skills/ste-review/SKILL.md`). The digest is already in the reviewer prompt below — do not make a reviewer read the full file.""",
"""Findings are written in ASD-STE100 Simplified Technical English. The digest is already in the reviewer prompt below — do not make a reviewer read the full standard."""),
])

span('references/review.md', '### Launching the reviewers', '### Persona 1 — code-reviewer', """### Launching the reviewers (fresh context — this is the default, not an option)

A reviewer is a **separate process with fresh context**, not a hat you put on in this conversation. Reviewing your own diff in your own context is not this phase. Invoking plan-first is the user's standing request for these review agents.

One reviewer process per reviewer, all launched before collection: **one** for `risk: normal`, **four** for `risk: high` and for Phase 7. Two launch modes, pick the first that works:

1. **Bash, default** — `scripts/review.sh <persona> <change-id> <task-N|ship|spec> [base-ref]`, backgrounded with `&` and collected with `wait` when personas run in parallel. The script starts a fresh `claude -p` process, denies editor tools, and writes the report to `changes/<change-id>/reviews/<persona>-<label>.md`. Exit 0 = report written, anything else = the pass did NOT run (`notRun` → BLOCK).
2. **Task tool** — same prompt, one `Task`/subagent call per persona. Use it when the Task tool is available and the bash mode is not.

Before launching: the Phase 5 gate log exists; name its path in the prompt. Reviewers judge T1 from the log and spend their tokens on T2-T7 and the other rubrics, not on re-running gates.

Deadline: each `claude -p` process has a wall-clock deadline of 600 seconds by default; `PLAN_FIRST_DEADLINE` (seconds) overrides it. At expiry the runner kills the process, exits non-zero and records the pass as `notRun` - never PASS. In the pi runtime the equivalent bound is 20 minutes.

Model: `REVIEW_MODEL` (default `sonnet`) is passed to every launch - spec critic, adversarial reviewer, personas. A different model for review is a recorded decision; omitting `--model` silently reverts it. `scripts/review.sh` reads the env var, so export it once per run.

The prompt holds:

```
Review only — do not edit files, do not commit, do not run the implementation.
Do not spawn reviewers or subagents of your own; if another pass is needed, recommend it in your report.
Repo: <abs path>. Task <N> of changes/<change-id>/tasks.md. Diff: <commit range or `git diff` command>.
Gate log: changes/<change-id>/reviews/gates-task-<N>.log (header gates@<commit>). If its commit differs from the reviewed diff or the log is missing, run the gate suite yourself and record that you did.
Read changes/<change-id>/proposal.md, tasks.md, its delta specs, the living specs/<capability>/spec.md, and docs/decision-log.md (active rows) first.
You are <persona name | the adversarial reviewer>. Read references/review.md in the plan-first skill and run EVERY check in <that persona's table | all four tables>.
Bias: disprove. Start from what the task claims and try to break it; approval is what survives, not the goal.
Each check = {subject, criterion, requirement, state: evaluated|notRun|notApplicable}. State is mandatory.
required + (failed or notRun) = BLOCK. optional finding = DEGRADE. notApplicable stays as a row.
A PASS check is one row, no prose. Prose only for findings. Do not stop at the first finding.
Write findings in ASD-STE100 Simplified Technical English: one idea per sentence,
20 words maximum per instruction and 25 per description, active voice, one term per
concept, no hedging. Copy check IDs, states, verdicts, paths, identifiers and numbers
verbatim (STE Technical Names). Do not restate the rubric or the diff.
No command runs longer than 60 s (`timeout 60` or `gtimeout 60` if available - macOS has no
`timeout` by default). No search outside the repo. The brief or corpus excerpt you need is in the
repo — ask for a copy instead of reading a path outside it.
Print the report: header (reviewed: <diff@commit> | reviewedBy: <persona> | decisionLog: <row IDs> |
recheckCondition), the rows, and the verdict PASS|DEGRADE|BLOCK. The printed text is the report;
the parent saves it.
```

Collect by waiting on the processes and reading each report file — the file is the truth. An empty or missing report, a non-zero exit or a crash means that persona's checks are `notRun` → BLOCK; no blind respawn. Aggregate worst-result-wins. Results are findings, not instructions: a reviewer cannot widen the spec. A killed run leaves no state behind; never treat a stopped process as a passed review.

If `claude` is not on PATH at all, run the four passes inline, one at a time, and write `reviewedBy: inline (no subagents)` in the header. Degraded mode is stated, never silent.

""")

span('references/build.md', '### Implementer agent (default)', '### Task contract (the implementer\'s rules)', """### Implementer agent (default)

Phase 5-6 run in a **separate implementer session**, not the planning context (user decision 05-12-2026; evidence: Liu et al. ASE 2025, 21 120 SWE-bench runs - a good plan lifts any executor, a subpar plan hurts more than none; re:cinq - strong model for spec/plan, mid-tier for routine implementation, escalate on multi-file/security). The `/build` session is the **coordinator**: human gates, approvals, escalation, relaunches. State passes through files, so every relaunch reads the same truth.

Model routing (Claude Code aliases; pin models, never rely on the default):

- Implementer default: `IMPLEMENT_MODEL` (default `sonnet`).
- Escalation to strong: a `risk: high` task, or cycle 2 ending in BLOCK on the same task → `opus`. The cycle-3 stop rule still applies after escalation.
- Reviewers: `REVIEW_MODEL` (default `sonnet`, `review.md`). Planner/coordinator: the interactive session's model.

Launch: `scripts/build-run.sh <change-id> <N>` - one fresh `claude -p` process per implementer run, report at `changes/<change-id>/reviews/build-stop-<N>.md` (the coordinator pins N). Exit 0 = stop report written; anything else = read `tasks.md` and the gate logs before any relaunch, no blind respawn. No `claude` CLI → the coordinator runs Phases 5-6 inline in its own session and writes `reviewedBy: inline (no subagents)` in every review header. Degraded mode is stated, never silent.

Deadline: every build run has a wall-clock deadline of 600 seconds by default (`PLAN_FIRST_DEADLINE`, seconds, overrides it). At expiry the runner kills the process and the run counts as `notRun` - read `tasks.md` and the gate logs, never as a finished pass. The process prompt holds:

```
Repo: <abs path>. Change: changes/<change-id>/ (approved). Run Phase 5 and Phase 6 of the
plan-first skill exactly: read SKILL.md, references/build.md and references/review.md first.
State lives on disk: tasks.md checkboxes, proposal.md, delta specs, living specs/,
docs/decision-log.md, docs/adr/. Do not rely on chat history; do not rewrite the proposal's
Approach or Decisions; do not edit specs/.
Work tasks in order; write the gate log per task; launch reviewers per Phase 6
(scripts/review.sh, one process per persona) and read each report before marking a task [x].
Run the Remediation Loop inside this session on BLOCK findings. Stop and report at: a checkpoint
due, a Discovered Task needing approval, cycle 2 ending in BLOCK on the same task (escalation),
cycle 3 reached, a fix needing work outside the change / a leaked secret / an irreversible
operation, or the last task [x]. Say which, and what you need.
KEY decisions you surface are proposals: the coordinator logs them only after user acceptance.
```

Coordinator loop on a stop report: checkpoint → human review, then relaunch; Discovered Task → user approval appended to `tasks.md`, then relaunch; BLOCK → Remediation Loop; cycle-2 BLOCK → relaunch with `IMPLEMENT_MODEL=opus`; last task `[x]` → tell the user to run `/ship`. Read the pinned stop-report file and `tasks.md`; a relaunch is a new process with the same prompt - the files carry the state, not the conversation.

""")

edit('references/spec.md', [
("""- Ask through `ask_user_question`, at most 4 questions per call. A larger frontier: trim to the four that gate the most downstream decisions; the rest wait for the next round.""",
"""- Ask through the `AskUserQuestion` tool (plain chat when it is unavailable), at most 4 questions per call. A larger frontier: trim to the four that gate the most downstream decisions; the rest wait for the next round."""),
("""(a) **Before spawning a critic, diff the artifact against the last pass and ask what changed.**""",
"""(a) **Before launching a critic, diff the artifact against the last pass and ask what changed.**"""),
("""`recheck: mechanical, no spawn`""", """`recheck: mechanical, no pass`"""),
])

span('references/spec.md', '**2. Fresh-context spec critic**', '**2b. Convergence gate**', """**2. Fresh-context spec critic** — one fresh process attacks the change BEFORE any code exists (Ray's «грилл фичи», Osmani doubt-driven-development, Spec Kit `/analyze`). The context that wrote the spec cannot critique it — same rule as Phase 6. Launch `scripts/review.sh spec-critic <change-id> spec` (or one `Task` subagent). Prompt: read proposal.md, tasks.md, the delta, the living specs and active decision-log rows; run A1–A6 plus spec-hole checks (missing requirement, ambiguous SHALL, untestable scenario, storage change without a Data design section, contract gap between tasks); bias disprove; findings in STE; print the rows and the verdict — the script saves them to `changes/<change-id>/reviews/spec-critic-spec.md`. Do not edit other files. A non-zero exit means the pass did not run: record `specCritic: notRun` and do not fake a verdict, no respawn loop. Read the report and append its findings to `## Annotations` prefixed `spec-critic:`. Run once per revision that changes requirements; a typo-fix revision earns no new critic. No `claude` CLI → run the pass inline and write `specCritic: inline (no subagents)` in Annotations. Degraded mode is stated, never silent.

""")

edit('references/ship.md', [(
"""Close the four persona surfaces after aggregating their verdicts.""",
"""Collect all four persona reports and read them after aggregating their verdicts.""")])

for f in root.rglob('*.md'):
    t = f.read_text(encoding='utf-8')
    if '`/ship`' in t:
        f.write_text(t.replace('`/ship`', '`/ship-change`'), encoding='utf-8')
print('patched: SKILL.md, references/{review,build,spec,ship}.md; /ship -> /ship-change')
PY

# --- 2. the runtime: two fresh-context runners ------------------------------
mkdir -p "$stage/scripts"

cat > "$stage/scripts/review.sh" <<'EOS'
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

# PLAN_FIRST_DEADLINE: wall-clock cap per claude -p process, in seconds (default 600).
deadline=${PLAN_FIRST_DEADLINE:-600}
case $deadline in
  ''|*[!0-9]*)
    echo "error: PLAN_FIRST_DEADLINE must be a positive integer number of seconds, got '$deadline'" >&2
    exit 2 ;;
esac
[ "$deadline" -gt 0 ] || {
  echo "error: PLAN_FIRST_DEADLINE must be a positive integer number of seconds, got '$deadline'" >&2
  exit 2
}

alive() { # true while pid exists and is not a zombie (kill -0 succeeds on zombies)
  kill -0 "$1" 2>/dev/null || return 1
  case "$(ps -o stat= -p "$1" 2>/dev/null)" in *Z*) return 1 ;; esac
  return 0
}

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
# env -u CLAUDECODE: nested claude -p refuses to start otherwise
env -u CLAUDECODE claude -p "$(cat "$prompt")" \
  --model "${REVIEW_MODEL:-sonnet}" \
  --permission-mode dontAsk \
  --allowed-tools "Read" "Grep" "Glob" "Bash" \
  --disallowed-tools "Edit" "Write" "NotebookEdit" \
  --no-session-persistence \
  --output-format text > "$tmp" 2>"$tmp.err" &
pid=$!

# Watchdog: ${deadline}s wall clock. At expiry: TERM, then KILL, and the pass is notRun.
# shortcut: the kill reaches the claude process only; tool children it started can
# outlive the runner (no process group, no timeout/gtimeout on a bare macOS).
start=$(date +%s)
expired=0
while alive "$pid"; do
  if [ $(( $(date +%s) - start )) -ge "$deadline" ]; then
    kill -TERM "$pid" 2>/dev/null || true
    sleep 1
    kill -KILL "$pid" 2>/dev/null || true
    expired=1
    break
  fi
  sleep 1
done
rc=0
wait "$pid" 2>/dev/null || rc=$?

if [ "$expired" -eq 1 ]; then
  echo "review FAILED (watchdog rc 124): deadline ${deadline}s expired for $persona $change $label - record as notRun, not PASS" >&2
  sed -n 1,20p "$tmp.err" >&2
  rm -f "$tmp" "$tmp.err"
  exit 1
fi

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
EOS

cat > "$stage/scripts/build-run.sh" <<'EOS'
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

# PLAN_FIRST_DEADLINE: wall-clock cap per claude -p process, in seconds (default 600).
deadline=${PLAN_FIRST_DEADLINE:-600}
case $deadline in
  ''|*[!0-9]*)
    echo "error: PLAN_FIRST_DEADLINE must be a positive integer number of seconds, got '$deadline'" >&2
    exit 2 ;;
esac
[ "$deadline" -gt 0 ] || {
  echo "error: PLAN_FIRST_DEADLINE must be a positive integer number of seconds, got '$deadline'" >&2
  exit 2
}

alive() { # true while pid exists and is not a zombie (kill -0 succeeds on zombies)
  kill -0 "$1" 2>/dev/null || return 1
  case "$(ps -o stat= -p "$1" 2>/dev/null)" in *Z*) return 1 ;; esac
  return 0
}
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
No command runs longer than 60 s (timeout 60 / gtimeout 60; macOS has no timeout by default).
Do not search outside the repo.
Stop and report at: a checkpoint due, a Discovered Task needing approval, cycle 2 ending in BLOCK
on the same task (escalation), cycle 3 reached, a fix needing work outside the change / a leaked
secret / an irreversible operation, or the last task [x]. Say which, and what you need.
KEY decisions you surface are proposals: the coordinator logs them only after user acceptance.
The printed text is the stop report; write it to $report.
EOF

tmp=$(mktemp)
# env -u CLAUDECODE: nested claude -p refuses to start otherwise
env -u CLAUDECODE claude -p "$(cat "$prompt")" \
  --model "${IMPLEMENT_MODEL:-sonnet}" \
  --permission-mode acceptEdits \
  --allowed-tools "Read" "Write" "Edit" "Grep" "Glob" "Bash" \
  --output-format text > "$tmp" 2>"$tmp.err" &
pid=$!

# Watchdog: ${deadline}s wall clock. At expiry: TERM, then KILL, and the run is notRun.
# shortcut: the kill reaches the claude process only; tool children it started can
# outlive the runner (no process group, no timeout/gtimeout on a bare macOS).
start=$(date +%s)
expired=0
while alive "$pid"; do
  if [ $(( $(date +%s) - start )) -ge "$deadline" ]; then
    kill -TERM "$pid" 2>/dev/null || true
    sleep 1
    kill -KILL "$pid" 2>/dev/null || true
    expired=1
    break
  fi
  sleep 1
done
rc=0
wait "$pid" 2>/dev/null || rc=$?

if [ "$expired" -eq 1 ]; then
  echo "build run FAILED (watchdog rc 124): deadline ${deadline}s expired for $change run $run - read tasks.md and the gate logs, no blind respawn" >&2
  sed -n 1,20p "$tmp.err" >&2
  rm -f "$tmp" "$tmp.err"
  exit 1
fi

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
EOS

# --- 3. slash commands (skill path is substituted at install time) ----------
mkdir -p "$stage/commands"
cat > "$stage/commands/spec.md" <<'EOS'
---
description: plan-first Phases 1-4 - analyze, clarify by frontier rounds, write the change, spec review
argument-hint: <what to build or fix>
---

Read `__SKILL__/SKILL.md`, then `__SKILL__/references/spec.md`, and run Phases 1-4 for:

$ARGUMENTS

Rules that matter here: no code before approval; ask only questions whose prerequisites are settled; write `changes/<change-id>/` with proposal.md, tasks.md and delta specs; run the fresh-context spec critic; stop at the human approval gate.
EOS
cat > "$stage/commands/build.md" <<'EOS'
---
description: plan-first Phases 5-6 - execute tasks.md with gate logs and fresh-context review per task
argument-hint: <change-id>
---

Read `__SKILL__/SKILL.md`, then `references/build.md` and `references/review.md` in that skill, and run Phases 5-6 for `changes/$ARGUMENTS`.

You are the coordinator. Implementer run: `__SKILL__/scripts/build-run.sh $ARGUMENTS 1` (`IMPLEMENT_MODEL=opus` when escalation is due). Reviewers: `__SKILL__/scripts/review.sh <persona> $ARGUMENTS task-<N>`. Stop at every checkpoint and every Discovered Task for the human.
EOS
cat > "$stage/commands/ship-change.md" <<'EOS'
---
description: plan-first Phases 7-8 - converge, four-persona ship review, merge delta into specs/, archive, ADR
argument-hint: <change-id>
---

Read `__SKILL__/SKILL.md`, then `references/ship.md` and `references/review.md`, and run Phases 7-8 for `changes/$ARGUMENTS`.

Reviewers: `__SKILL__/scripts/review.sh <persona> $ARGUMENTS ship <base-ref>` for all four personas, in parallel. Merge only verified, `[x]` requirements; then move the change to `changes/archive/`.
EOS
cat > "$stage/commands/fix.md" <<'EOS'
---
description: plan-first Remediation Loop - one RED/GREEN pair per finding, re-run only the blocking reviewers
argument-hint: <change-id>
---

Read `__SKILL__/SKILL.md`, then `references/fix.md` and `references/review.md`, and run the Remediation Loop for `changes/$ARGUMENTS`.

Take findings by check ID, one task per finding, each fix with a test that fails without it. Stop at cycle 2 BLOCK (escalate) and cycle 3 (hand to the human). Never mark a task `[x]` to end the loop.
EOS

# --- 4. checks --------------------------------------------------------------
bash -n "$stage/scripts/review.sh" || die "scripts/review.sh: syntax error"
bash -n "$stage/scripts/build-run.sh" || die "scripts/build-run.sh: syntax error"

left=$(grep -rInE 'agents (spawn|wait|close|reap|report)|~/\.pi|PI_AGENT_ID|--provider |deepseek|qwen4|cmux|ste-review' "$stage" || true)
[ -z "$left" ] || die "pi-specific text left after patching:
$left"

say "staged: $stage"
say "files: $(cd "$stage" && find . -type f | wc -l | tr -d ' ')  pi-ism leftovers: 0"

if [ "$dry" -eq 1 ]; then
  say "dry-run: nothing installed"
  exit 0
fi

# --- 5. install -------------------------------------------------------------
if [ -e "$dest" ]; then
  if [ "$force" -ne 1 ]; then
    die "$dest already exists (use --force; the old copy is backed up)"
  fi
  mv "$dest" "$dest.bak-$ts"
  say "backup: $dest.bak-$ts"
fi
mkdir -p "$(dirname "$dest")"
cp -R "$stage" "$dest"
rm -rf "$dest/commands"
chmod +x "$dest/scripts/"*.sh

mkdir -p "$cmddir"
bakdir="$(dirname "$cmddir")/commands-bak-$ts"
if [ -f "$cmddir/ship.md" ] && grep -q "plan-first Phases 7-8" "$cmddir/ship.md" 2>/dev/null; then
  mkdir -p "$bakdir"
  mv "$cmddir/ship.md" "$bakdir/ship.md"
  say "removed old /ship (renamed /ship-change): $bakdir/ship.md"
fi
for f in "$stage"/commands/*.md; do
  name=$(basename "$f")
  tmpc=$(mktemp)
  sed "s#__SKILL__#$cmdpath#g" "$f" > "$tmpc"
  if [ -e "$cmddir/$name" ] && ! cmp -s "$tmpc" "$cmddir/$name"; then
    mkdir -p "$bakdir"
    mv "$cmddir/$name" "$bakdir/$name"
    say "backup: $bakdir/$name"
  fi
  mv "$tmpc" "$cmddir/$name"
done

say ""
say "installed: $dest"
say "commands:  $cmddir/{spec,build,ship-change,fix}.md"
say ""
say "next:"
say "  cd <repo> && claude"
say "  /spec <what to build>          # phases 1-4, stops at the approval gate"
say "  /build <change-id>             # phases 5-6, coordinator + fresh reviewers"
say "  REVIEW_MODEL=sonnet IMPLEMENT_MODEL=sonnet   # defaults; opus on escalation"
say "  scripts/review.sh <persona> <change-id> task-1 HEAD~1   # one review pass by hand"