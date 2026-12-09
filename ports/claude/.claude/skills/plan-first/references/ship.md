# Plan-first — Phases 7-8 (ship)

Part of plan-first. Parent: `../SKILL.md` (read first). Fan-out rubrics and report format: `review.md`. Remediation on BLOCK: `fix.md`.

## Phase 7 — Converge (fan-out, then merge and archive)

When all tasks in `changes/<change-id>/tasks.md` are `[x]`:

1. Re-run the full gate suite once (tests, lint, typecheck, build, configured structural checks) in bash; run StrykerJS on the files the change touched (`--mutate`, break threshold from config; skip when no source file changed); write `changes/<change-id>/reviews/gates-ship.log` with the same `gates@<commit>` header and pass it to the four personas.
2. Run the **four-persona fan-out** from Phase 6 (`review.md`) on the complete change (diff against the base), not per task. This is the one place where four contexts are always worth it. A BLOCK or a red gate here goes to the **Remediation Loop** (`/fix`), not to an ad-hoc fix. Collect all four persona reports and read them after aggregating their verdicts.
3. Diff the final state against the change: every task has evidence (test/file/behavior) — list it.
4. Every key decision taken during execution has a decision-log row; no row was rewritten.
5. **Merge the delta into the living spec.** For each `changes/<change-id>/specs/<capability>/spec.md`: ADDED → append the requirement; MODIFIED → replace the whole requirement of that name; REMOVED → delete it. Create `specs/<capability>/spec.md` when the capability is new. Merge only what is `[x]` and green — the living spec carries verified behavior, never intent.
6. **Archive**: move `changes/<change-id>/` to `changes/archive/<YYYY-MM-DD>-<change-id>/`. The delta stays inside the archived folder as the record of what changed; `specs/` now carries the result.
7. Report: `Change <change-id> converged: <N>/<N> tasks verified, gates green, ship review: <verdict>. Merged into specs/<capabilities>. Archived to changes/archive/<date>-<id>/. Decision log: <N> rows, <M> active.`

Merge and archive are one step. A merged spec without an archived change, or an archived change without a merge, leaves the two truths out of sync. If either half fails, say which and stop — never leave half of it done.

## Phase 8 — Decision Log (ADR)

If the proposal's `## Decisions` section contains choices worth remembering (architecture, tech choice, rejected alternative, API contract):

1. Create `docs/adr/NNNN-<short-title>.md` (next number after the highest existing one, 4 digits).
2. Format:

```markdown
# NNNN. <Short title>

Date: YYYY-MM-DD

## Context
<what problem, what constraints>

## Decision
<what we chose>

## Consequences
<what gets easier, what gets harder, what to watch>
```

3. Link it from its decision-log row: append `→ [ADR NNNN](adr/NNNN-<short-title>.md)` to that row's Decision cell.
4. Mention the ADR in the final report.

If the repo has no `docs/adr/`, create the folder. If the decision is trivial (no alternative, no future cost), skip the ADR — not every task earns one.

