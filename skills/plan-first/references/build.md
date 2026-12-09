# Plan-first — Phase 5 (build)

Part of plan-first. Parent: `../SKILL.md` (read first). Review gate rubrics, launch mechanics and report format: `review.md` - read before launching reviewers. Remediation: `fix.md`.

## Phase 5 — Execute the Plan

### Implementer agent (default)

Phase 5-6 run in a **separate implementer session**, not the planning context (user decision 05-12-2026; evidence: Liu et al. ASE 2025, 21 120 SWE-bench runs - a good plan lifts any executor, a subpar plan hurts more than none; re:cinq - strong model for spec/plan, mid-tier for routine implementation, escalate on multi-file/security). The `/build` session is the **coordinator**: human gates, approvals, escalation, relaunches. State passes through files, so every relaunch reads the same truth.

Model routing:

- Implementer default: `provider: "qwen-token-plan-individual", model: "deepseek-v4.1-flash-1017"` (standing routing: routine subagents on plan flash). Plan quota exhausted → `provider: "deepseek", model: "deepseek-v4-flash"` (metered).
- Escalation to strong: a `risk: high` task, or cycle 2 ending in BLOCK on the same task → `provider: "qwen-token-plan-individual", model: "qwen4-max"` (quota → `deepseek/deepseek-v4-pro`). The cycle-3 stop rule still applies after escalation.
- Reviewers: metered `deepseek/deepseek-v4-flash` (Phase 6). Planner/coordinator: the interactive session's model.

Launch: one `agents spawn` per implementer run - `--role build --title "build: <change-id>" --cwd <repo> --prompt-file <file> --report-path changes/<change-id>/reviews/build-stop-<N>.md` (N = launch number, the coordinator pins the path), `--deadline` sized to the run (default 20m), provider/model per routing. Stdout prints `agent_id surface started|unconfirmed`; `unconfirmed` → inspect the surface before retrying, never respawn blindly. No `agents` CLI → the coordinator runs Phases 5-6 inline in its own session and writes `reviewedBy: inline (no subagents)` in every review header. Degraded mode is stated, never silent. The prompt file holds:

```
Repo: <abs path>. Change: changes/<change-id>/ (approved). Run Phase 5 and Phase 6 of
~/.pi/agent/skills/plan-first/SKILL.md exactly. State lives on disk: tasks.md checkboxes,
proposal.md, delta specs, living specs/, docs/decision-log.md, docs/adr/. Do not rely on
chat history; do not rewrite the proposal's Approach or Decisions; do not edit specs/.
Work tasks in order; write the gate log per task; launch reviewers per Phase 6.
Close each reviewer after aggregating its verdicts (`agents close --id <agent_id>`); run
`agents reap` before stopping; your stop report confirms children closed.
Write the stop report to the pinned report path, then run `agents report`.
Run the Remediation Loop inside this session on BLOCK findings. Stop and report at: a checkpoint
due, a Discovered Task needing approval, cycle 2 ending in BLOCK on the same task (escalation),
cycle 3 reached, a fix needing work outside the change / a leaked secret / an irreversible
operation, or the last task [x]. Say which, and what you need.
KEY decisions you surface are proposals: the coordinator logs them only after user acceptance.
```

Coordinator loop on a stop report: checkpoint → human review, then relaunch; Discovered Task → user approval appended to `tasks.md`, then relaunch; BLOCK → Remediation Loop; cycle-2 BLOCK → relaunch on the strong model; last task `[x]` → tell the user to run `/ship`. Collect with `agents wait --ids <id>` + reading the pinned stop-report file; on deadline expiry `agents wait` has ALREADY closed the implementer surface (status `timeout`) - read tasks.md and the gate logs for state before any relaunch, no blind respawn. A relaunch is a fresh session with the same prompt - the files carry the state, not the conversation. After consuming a stop report, close that implementer (`agents close --id <agent_id>`) before any relaunch; the report must confirm its reviewers were closed.

### Task contract (the implementer's rules)

1. Work through tasks **in order**, one at a time.
2. After each task: implement + the tests from the Testing Strategy. An A7 parser-class task (`spec.md`) ships either its named limit class or its differential corpus as a task artifact with those tests. On `risk: high` tasks run **TDD** instead: write the tests FIRST from the task's Acceptance and the delta scenarios; run them and confirm RED for the right reason (missing behavior, not import/typo errors); record a `red@<commit>` line in the gate log; then implement to GREEN **without editing the tests** (a test change needs a basis in the spec - T5); refactor. No mock implementations: a stub that satisfies the tests is not the task's implementation.
3. Run the gate suite (tests, lint, typecheck, build, plus configured structural checks: dependency-cruiser, `ast-grep scan`, knip) in bash - no LLM tokens - and write `changes/<change-id>/reviews/gates-task-<N>.log` (`gates-batch-<N>.log` for a text group, `review.md`), header line `gates@<commit>: <commands run>` (plus the `red@<commit>` line when TDD ran). On `risk: high` tasks also run StrykerJS on the changed files (`--mutate`, break threshold from config; skip when the task changed no source file). This log is the T1 evidence for the Phase 6 reviewer. Counts are pasted from the command output, never retyped in prose: an `rg -c` pin prints nothing and exits 1 at zero matches, so paste `0`, not the exit code. The log is append-only: a correction is a new entry, never an edit of an existing one. When prose and the pasted line disagree, the line is the truth.
4. Mark the task done in `changes/<change-id>/tasks.md`: `- [ ]` → `- [x]`, only after that task's Phase 6 verdict. In a text group the mark waits for the batch review.
5. State which task you are starting before you begin it.
6. Do not start the next task until the current one is complete AND passes Phase 6. Text-only tasks are the exception: implement the group, then run ONE batch adversarial reviewer at the checkpoint before marking any of them `[x]` (batch option and report format: `review.md`).
7. Do not perform any work not listed in the change.

If an unlisted task is required:
- Stop.
- Add it under `## Discovered Tasks` in `tasks.md`, with its own requirement in the delta if it changes behavior.
- Tell the user what was found and why it is needed.
- Ask for approval before continuing.

