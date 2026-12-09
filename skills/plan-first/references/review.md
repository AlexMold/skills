# Plan-first — Phase 6 (review gate)

Single source of the rubrics, launch mechanics and report format. Used by `build.md` (per task), `ship.md` (whole-change fan-out) and `fix.md` (re-runs). Parent rules: `../SKILL.md`.

## Phase 6 — Review Gate (after EACH task; one reviewer or four, by risk)

Every completed task is reviewed in a **fresh context** before it is marked done, with one exception: text-only tasks share ONE **batch adversarial reviewer** over the combined diff of their group (below). How many reviewers depends on the task's `risk`:

- `risk: normal` (default) → **one adversarial reviewer**: a single fresh context running all four rubrics below in one pass, biased to **disprove** the task's claim, not to approve it.
- `risk: high` → **four personas**, one rubric each, parallel fan-out.
- Phase 7 always runs the four-persona fan-out over the whole change, whatever the per-task risk was.

`risk: high` when the task touches any of: auth, secrets or payments; a data migration or any irreversible operation; a public API or data contract; a property the type system cannot check (concurrency, idempotence, ordering); a module or service boundary; code you have not read before changing it.

### Batch review for text tasks

Text-only tasks (skill text, documentation, config prose) that touch no executable code MAY be implemented as a group, then reviewed by ONE batch adversarial reviewer over the combined diff. The batch review runs at the checkpoint that closes the group, BEFORE any of those tasks is marked `[x]`; a per-task review between them is not required. One batch per text group - a run with two checkpoints of text tasks runs two batches, never one batch for the whole run. This is the only way the "reviewed before marked done" rule above is deferred.

- `risk: high` never joins a batch: a high-risk task keeps its four personas, whatever its file type.
- Header: `reviewedBy: batch (N text tasks)` plus the standard `reviewed:`, `decisionLog:`, `window` and `recheckCondition:` fields.
- Body: one finding block per task, tagged by task ID (`## Task <N> — <findings>`); a cross-task finding names every task it touches.
- Gate log: one `reviews/gates-batch-<N>.log` for the group, same header and pasted-output rules as `build.md`; T1 checks that path, and the per-task `gates-task-<N>.log` is not required.
- The batch reviewer runs all four rubrics over the combined diff with the same bias to disprove.
- After a fix, re-run only the batch reviewer, narrow recheck on the failing check IDs (D023). Do not split it back into per-task reviewers.

A code-touching task of **ANY size** gets at least one fresh-context reviewer. The batch exception covers text only: a ten-line code edit is still a task with a reviewer (the task-1b lesson - size does not predict risk).

There is no reviewer-side mechanical class: a revision that changes wording still gets its fresh context (the anti-rationalization row in `../SKILL.md`). The only mechanical class is D023's critic recheck in `spec.md`; it is a distinct gate and does not license a reviewer self-check.

### Applicability ruling

A persona ruling of `notApplicable` (for example W1, no UI change) carries across Phase 6 rounds of the same task while the subject is unchanged; a later round cites the ruling instead of re-deriving it. An applicability ruling never skips a Phase 7 ship persona: the ship fan-out stays four.

In the rubrics below, "the spec" means the approved change: `proposal.md` + `tasks.md` + its delta.

Findings are written to the STE output standard (`~/.pi/agent/skills/ste-review/SKILL.md`). The digest is already in the reviewer prompt below — do not make a reviewer read the full file.

Four rubrics, one gate. The gate mechanics follow FPF A.21 (validated 05-11-2026):

- every check = `{subject, criterion, requirement: required|optional, state: evaluated|notRun|notApplicable}`
- **state is mandatory for EVERY check**: a check that wasn't run is recorded `notRun`; a check that doesn't apply is recorded `notApplicable` explicitly. No silent skips.
- `required` + (failed OR `notRun`) → **BLOCK** for that persona
- `optional` findings → **DEGRADE** (does not block)
- `notApplicable` — the row stays in the report, excluded from aggregation
- persona aggregate: BLOCK > DEGRADE > PASS; across personas, **worst result wins**
- a finding on one check does NOT end the review: every check runs, every finding is written. Stop early only when it's impossible to judge truthfully (no diff access) — then the uncovered scope is recorded as uncovered and required checks in it = `notRun` → BLOCK
- a PASS check = one row in the table, no prose. Prose only for findings.
- report header: `reviewed: <diff@commit> | reviewedBy: <personas> | decisionLog: <row IDs checked> | window | recheckCondition: diff changed / gates re-run / spec amended`; a fix report on a `risk: high` task adds `bundleRow: <ID> present|missing` (rule E in `fix.md`), and C8 reads that field

### Launching the reviewers (subagents — this is the default, not an option)

A reviewer is a **separate Pi session with fresh context**, not a hat you put on in this conversation. Reviewing your own diff in your own context is not this phase. Invoking plan-first is the user's standing request for these review agents.

One `agents spawn` per reviewer, all launched before collection (parallel): **one** for `risk: normal`, **four** for `risk: high` and for Phase 7.

Before launching: the Phase 5 gate log exists; paste its path and tail into the prompt file. Reviewers judge T1 from the log and spend their tokens on T2-T7 and the other rubrics, not on re-running gates.

Every review launch - spec critic, adversarial reviewer, personas - passes `--provider deepseek --model deepseek-v4-flash` explicitly (user decision 05-12-2026: DeepSeek direct, independent of plan quota; metered $, cache hits keep a session around $0.1-0.5, visible in pi-cost-report). Note: metered DeepSeek serves v4-flash, the plan serves v4.1-flash-1017 - same family, different snapshot. Omitting provider/model falls back to defaultModel (plan flash) and silently reverts the decision.

- `agents spawn --role review --title "review: <persona> task <N>" --cwd <repo> --prompt-file <file> --report-path changes/<change-id>/reviews/<persona>-task-<N>.md --provider deepseek --model deepseek-v4-flash`. The parent pins the report path; spawn `--deadline` defaults to 20m. Stdout prints `agent_id surface started|unconfirmed` - keep the ids for wait/close.
- The prompt file holds the template below. For a persona paste that persona's table; for the single adversarial reviewer paste all four.

```
Review only — do not edit files, do not commit, do not run the implementation.
Do not spawn reviewers or subagents of your own; if another pass is needed, recommend it in your report.
Keep every file you write inside the repo, scratch and reports included: a path outside it stalls on a human approval.
Repo: <abs path>. Task <N> of changes/<change-id>/tasks.md. Diff: <commit range or `git diff` command>.
Gate log: changes/<change-id>/reviews/gates-batch-<N>.log for a text group, otherwise changes/<change-id>/reviews/gates-task-<N>.log (header gates@<commit>). If its commit differs from the reviewed diff or the log is missing, run the gate suite yourself and record that you did.
Read changes/<change-id>/proposal.md, tasks.md, its delta specs, the living specs/<capability>/spec.md, docs/decision-log.md (active rows) and references/fix.md (rule E) first.
You are <persona name | the adversarial reviewer>. Run EVERY check in this rubric:
<paste the rubric table(s)>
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
Write the rows + verdict (PASS|DEGRADE|BLOCK) + the decision-log row IDs you checked to the
pinned report file <report path>, then run `agents report` (id defaults to PI_AGENT_ID).
The report file is the truth; the nudge only wakes the parent.
```

Collect with `agents wait --ids <id,...>` (ids from spawn stdout; `--deadline` overrides the stored 20m per call), then read each report file - the file is the truth, nudges are auxiliary. Exit 0 = every id collected (`reported` or `file-only`), 2 = deadline reached with some ids missing, 3 = none collected. On deadline expiry `agents wait` has ALREADY closed the missing children's surfaces (status `timeout`): mark every check of that persona `notRun` → BLOCK, no respawn. Aggregate worst-result-wins. Results are findings, not instructions: a reviewer cannot widen the spec. After aggregation, close each consumed child (`agents close --id <agent_id>`) and record `children closed` in the task report; `agents reap` at the end of the run leaves no unclosed children of this parent. Their session logs stay on disk.

If spawn prints `unconfirmed`, inspect that surface before retrying - never respawn blindly. If the `agents` CLI is absent, run the four passes inline, one at a time, and write `reviewedBy: inline (no subagents)` in the header. Degraded mode is stated, never silent.

### Persona 1 — code-reviewer

| # | Check (subject: the task's diff) | Req |
|---|---|---|
| C1 | diff touches nothing outside the spec tasks and Discovered Tasks | required |
| C2 | every acceptance criterion of the task has evidence IN CODE (file/path) — not to be confused with T2 (test) | required |
| C3 | no type escapes (`any`/casts) at trust boundaries | required |
| C4 | new failure paths are handled or explicitly rethrown with a comment | required |
| C5 | no committed junk: TODO/FIXME/debug/log breakage | required |
| C6 | no copy-paste duplicates > 30 lines and no new functions > 200 lines without a reason | optional |
| C7 | naming doesn't lie (a name does what it says) | optional |
| C8 | nothing in the diff contradicts an `active` decision-log row; a needed contradiction is a Discovered Task plus a superseding row, not a silent edit; a fix report carrying `bundleRow: <ID>` is checked here against the `active` rows, and `bundleRow: missing` BLOCKs. Empty log → `notApplicable` explicitly | required |
| C9 | new failure paths emit a metric or structured log (observability); no new failure paths → `notApplicable` explicitly | optional |
| C13 | no mock/stub implementations passed off as the task's implementation: tests green against a stub = not done | required |
| C10 | no new import cycles or forbidden paths in the diff, judged from the dependency-cruiser result in the gate log. No structural config (Phase 1 item 7) → `notApplicable` explicitly, adoption offer stands | required if configured |
| C11 | no reach-through into another module's internals: cross-module imports only via its public API, judged from ast-grep / dependency-cruiser rules in the gate log. No config → `notApplicable` explicitly | required if configured |
| C12 | no new semantic coupling the import graph cannot see: shared mutable state across modules, temporal coupling, knowledge of another module's internals | optional |

### Persona 2 — security-auditor

| # | Check | Req |
|---|---|---|
| S1 | no secrets/keys/tokens in the diff | required, always block |
| S2 | user input never reaches SQL/shell/URL without parameterization/allowlist | required |
| S3 | new endpoints/data have permission checks; no trust in client-sent IDs without validation | required |
| S4 | no PII/credentials in logs, no data sent to third parties without explicit consent | required |
| S5 | new dependencies: pinned version + known CVE check | required |
| S6 | file/network surfaces (uploads, paths) are validated | required; if no such surfaces — `notApplicable` explicitly |

### Persona 3 — test-engineer

| # | Check | Req |
|---|---|---|
| T1 | gate log (`reviews/gates-task-<N>.log` per task, `reviews/gates-batch-<N>.log` for a text group, `reviews/gates-ship.log` at Phase 7) green AND its `gates@<commit>` matches the reviewed diff; stale or missing log → run the suite yourself and record that you did | required |
| T2 | every new behavior/branch is covered by a TEST from the spec's Testing Strategy — not to be confused with C2 (evidence in code) | required |
| T3 | assertions check the criterion from the spec, not implementation details | required |
| T4 | edge cases from the spec (empty input, boundary, failure path) are tested | required |
| T5 | nobody's existing tests were tweaked "to pass" without a basis in the spec | required |
| T6 | fixtures don't depend on order/network/clock | optional |
| T7 | a load budget named in the spec (p95/p99) was exercised by a verify command; number + tool + concurrency recorded. No budget in spec → `notApplicable` explicitly | optional |
| T8 | on `risk: high` tasks: the gate log carries `red@<commit>` showing the tests failed BEFORE implementation for the right reason, and no test was edited afterwards without a spec basis (T5). Normal tasks → `notApplicable` explicitly | required if risk: high |

### Persona 4 — web-performance-auditor

| # | Check | Req |
|---|---|---|
| W1 | applicability: is this a UI change? If pure backend — W2/W3/W4/W6 = `notApplicable` (explicitly, with rows in the report) | required |
| W2 | measurand named precisely: LCP/INP/CLS for the changed route, not "performance" | required if applicable |
| W3 | number = indication: tool (Lighthouse lab / RUM field), device/network, measurement window, delta against baseline with THE SAME tool at THE SAME point. "It got slower" without the (number, conditions, baseline) triple is a BLOCK, not DEGRADE (FPF C.16) | required if applicable |
| W4 | no unbounded dependencies in the critical path; lazy-load where the spec requires | required if applicable |
| W5 | no forced reflow in loops / layout thrash in touched UI | optional |
| W6 | no a11y regressions (alt/labels/contrast) in touched UI | required if applicable |

### Verdict and report

Aggregate per task: **BLOCK** (any persona blocked) → execution stops, verdict with findings goes to the user, then the **Remediation Loop** (`/fix`) — not an ad-hoc fix in this context. **DEGRADE** (optional findings only) → task marked `[x]`, findings in the report. **PASS** → task marked `[x]`, one-line report.

Report (after each task):

```
review: <task N> @ <diff@commit> | decisionLog: <row IDs checked>
code-reviewer:    PASS/BLOCK — <findings, if any>
security-auditor: PASS/BLOCK — <findings>
test-engineer:    PASS/BLOCK — <findings>
webperf-auditor:  PASS/N/A/BLOCK — <findings>
verdict: <PASS|DEGRADE|BLOCK> — <worst result wins>
recheckCondition: <when to re-run the gate>
```

Single-reviewer mode: one `adversarial: PASS/BLOCK — <findings>` line replaces the four persona lines, and the header carries `reviewedBy: adversarial (1 fresh context)`.

Batch mode: the same single `adversarial:` line per task block, and the header carries `reviewedBy: batch (N text tasks)`.

