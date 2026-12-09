# Plan-first — Remediation Loop (/fix)

Part of plan-first. Parent: `../SKILL.md` (read first). Implementer routing: `build.md`. Report header and rubrics: `review.md`.

## Remediation Loop (`/fix`)

Re-entry after a **BLOCK** verdict or a red gate. This is a loop **inside** a phase: the change already authorized the work, so work inside it needs no new approval. It runs inside the implementer session (Phase 5); the coordinator sees only the stop reports, not every cycle. A loop that advances phases by itself is forbidden - the user runs `/spec`, `/build`, `/ship-change`.

**Do not start the loop at all** when the finding is a secret in the diff (S1), or the fix needs an irreversible operation (deploy, migration, key rotation). Those are not code fixes: report and stop.

1. **Take the findings by check ID**, one task per finding. A red gate is a defect, not a review finding: triage it — reproduce → localize → reduce → fix to green. **Every fix ships a test that fails without it, in the same cycle**: one RED/GREEN pair per finding. A guard without a test is the same finding still open, not a new one. `T8` (`red@<commit>` in the gate log) still applies to `risk: high` only.
2. **Check the change boundary.** Work the change already covers → a task. Anything else → `## Discovered Tasks`, tell the user, **wait for approval**. A BLOCK is not permission to widen the change (FPF A.21).
3. **Title each task `Fix <check ID> (cycle N)`**, or `Fix <check ID> (cycle N, class: <name>)` when the BLOCKs recur in one mechanism/attack family - the cycle number and the class label live in `tasks.md`, so a fresh `/fix` session reads them instead of restarting the count. The label may be added at cycle 2 to name the family the cycle-1 findings belong to; that later labelling is the normal case, not an exception.
4. **Fix, then re-run only what the fix touched**: the affected gate, and only the reviewers that blocked. Not all four.
5. **Stop when any of these holds** - and say which:
   - the re-run is green → return to the phase you came from: `/build` for a task, `/ship-change` for the ship review
   - **cycle 2 ends in BLOCK on the same task** → escalate: stop and report; the coordinator relaunches the implementer on the strong model (Phase 5 routing, `build.md`) for cycle 3. When the two BLOCKs are one mechanism/attack family - evidenced by the **same check ID** in both cycles, or by a `class: <name>` label on the cycle titles, which cycle 2 writes when it recognises the family - present name-the-limit / redesign / differential-corpus options ALONGSIDE that relaunch at the same stop; the user may pre-commit the fallback to fire at any cycle. Naming a required finding as a limit is a USER decision (D028/D029, FPF A.21): the loop SHALL NOT auto-DEGRADE. The stop report records which branch ran: `class-fallback: presented (name-the-limit / redesign / corpus) | not fired (<why>)` - a silent relaunch is the evasion this line exists to stop. This enriches the escalation stop; it adds no second stop and changes no precedence.
   - **cycle 3 reached** → stop, report, hand to the user. Three cycles on the same finding means the approach is wrong, not the code.
   - every remaining finding is `optional` → DEGRADE, mark the task done, and record each one in `docs/known-debt.md` (`SKILL.md > Rules`). Do not fix them here.
   - the fix needs work outside the change, an irreversible operation, or S1 → stop and ask
6. **An optional finding never rides along into a required fix.** Bundling an optional finding into a required fix of a `risk: high` task needs an explicit user acknowledgment recorded as a decision-log row that names each optional by check ID, the trust-boundary function it touches, and names the regression risk - optionals on the same trust-boundary function widen the attack surface and can produce new required findings. The fix report header carries that row ID as `bundleRow: <D-row ID>`, and the reviewer records a `bundleRow: <ID> present|missing` row in its report after opening the log - C8 (`review.md`) consumes that row against the `active` rows, so `bundleRow: missing` BLOCKs the review; the confirmation is an act with a row, not a claim. Without the row the optionals go to a separate change or to `docs/known-debt.md` (the exit rule in `SKILL.md > Rules`).
7. **Report** the Phase 6 header (`review.md`) plus `cycle: N/3`, and the `recheckCondition` that would trigger another pass.

Never mark a task `[x]` to make the loop end. An unrun check is `notRun`, and `notRun` on a required check is BLOCK.
