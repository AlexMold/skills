# Plan-first — Phases 1-4 (spec)

Part of the plan-first skill. Parent rules, artifacts and decision log: `../SKILL.md` - read it first. Implementation contract: `build.md`; review rubrics: `review.md`.

## Phase 1 — Analyze the Project

Read the project silently before asking anything. Check:

1. Directory structure (top 2 levels)
2. `package.json`, `pubspec.yaml`, `go.mod`, `requirements.txt`, `Cargo.toml`, `pom.xml`, or equivalent
3. Existing dependencies and their versions
4. Build system and scripts (`Makefile`, `scripts/`, CI config)
5. `README.md` or `README.*`
6. The living spec (`specs/<capability>/spec.md`), in-flight changes (`changes/`), `docs/decision-log.md` (the `active` rows), `docs/adr/`, `docs/known-debt.md` (name the rows this change touches, or say none), open issue files
7. Structural gate config: dependency-cruiser, `sgconfig.yml` (ast-grep), knip, stryker. None → say so and offer adoption via https://github.com/mokevnin/dev-quality-gates `docs/adopt.md` as a separate change with plan + approval; never install silently.

Do not output analysis results unless directly relevant to your questions.

## Phase 2 — Clarify by Frontier Rounds (general → specific)

Map the change as a **design tree**: scope and boundaries at the root, contracts and behavior below them, edge cases at the leaves. The **frontier** is every decision whose prerequisites are already settled - the questions you can ask now without guessing answers you have not heard.

- Work in **rounds**: ask the whole frontier, wait for the answers, then compute the next frontier. General decisions before the specific ones that hang off them.
- Ask through `ask_user_question`, at most 4 questions per call. A larger frontier: trim to the four that gate the most downstream decisions; the rest wait for the next round.
- Only ask what is **critical and cannot be inferred** from the codebase. Facts are the agent's job - Phase 1 reading and exploration, never a question to the user.
- KEY answers become decision-log rows the moment they are taken; the rest land in the proposal's Context in Phase 3.
- **Stop** when the frontier is empty, or when you can predict the user's reaction to the next three questions (diminishing returns, Osmani interview-me). A trivial change exhausts its tree in one round - that is an outcome, not a rule.
- An unsettled frontier blocks Phase 3. Never assume missing information; never paper over an open decision with a default.

Wait for the user's response before the next round or before proceeding.

## Phase 3 — Write the Change (`changes/<change-id>/`)

Pick a short kebab-case id (`add-dark-mode`, `fix-sync-conflict`). Create the folder and three artifacts. Reuse the same id across revisions of the same change so history links up. Before creating the folder, check the scratch ignore rule: `git check-ignore -q changes/<id>/reviews/scratch-old/p` must exit 0, and a narrow rule is widened in `.gitignore` (`../SKILL.md > Rules`, scratch hygiene).

### `proposal.md`

```markdown
# <Change title>

## Goal
One sentence describing what will be built or fixed.

## Context
Why now, what exists today, what must not break.

## Approach
Chosen approach and rejected alternatives (one line each).

## Data design
Indexes, TTL/retention, migrations, sharding — only for changes that touch storage; omit the section otherwise.

## Decisions
- <significant choice + one-line reason>  → a decision-log row on approval, an ADR in Phase 8 if it earns one

## Notes
Constraints, known risks.
```

### `tasks.md`

```markdown
# Tasks — <change-id>

## Tasks

### 1. <Task name> — risk: normal|high, size: S
- [ ] <Concrete, measurable action>
Acceptance: <≤3 testable conditions> · Verify: <command> · Depends: <none|task N> · Files: <paths>

### 2. <Task name> — risk: normal, size: S
- [ ] <Concrete, measurable action>
Acceptance: ... · Verify: ... · Depends: 1 · Files: ...

### Checkpoint after tasks 1-3
- [ ] gates green · end-to-end flow works · human review before continuing

## Testing Strategy
What tests prove this works: unit/integration/e2e, edge cases, fixtures. Backend under load: name the budget (p95/p99 target, concurrency, tool) here or in the delta — check T7 verifies it. On `risk: high` tasks the tests are written first (TDD, `build.md`): name the expected RED reason here.

## Discovered Tasks
(empty until execution finds work the change did not cover)
```

### `specs/<capability>/spec.md` — the delta

Requirements with concrete scenarios, grouped by what happens to them. This is what Phase 7 merges into the living spec.

```markdown
## ADDED Requirements

### Requirement: <name>
The system SHALL <behavior>.

#### Scenario: <name>
- **WHEN** <trigger>
- **THEN** <observable result>

## MODIFIED Requirements

### Requirement: <existing name, written out in full with the change applied>
The system SHALL <new behavior>.

#### Scenario: <name>
- **WHEN** <trigger>
- **THEN** <observable result>

## REMOVED Requirements

### Requirement: <existing name>
Reason: <one line>
```

- A MODIFIED requirement is written out **in full**, not as a fragment: the merge replaces the whole requirement.
- Every task traces to a requirement in the delta. A task with no requirement is scope leak (A6).

- Tasks must be **small and independently verifiable**, ordered by dependency.
- Slice **vertically**: one working path through every layer (schema + API + UI for one action), never "all schemas, then all APIs, then wire it up".
- Size by files touched: XS 1 · S 1-2 · M 3-5 · L 5-8 · XL 8+. **L and XL get split further.** Split also when a task needs 2+ focused sessions, its acceptance criteria need 4+ bullets, it crosses two independent subsystems, or its title contains "and".
- Every task carries `risk`, `size`, acceptance criteria (≤3), a verify command, dependencies and files. No vague items like "fix things" or "improve code".
- A **checkpoint every 2-3 tasks**: gates green, the end-to-end flow works, human review before continuing. High-risk tasks go early — fail fast.
- If a `docs/adr/` exists, read recent ADRs before writing Approach — the change must not contradict recorded decisions.
- The change must not contradict an `active` decision-log row either. If it has to, name the row and let the user supersede it — never quietly diverge.
- The delta must be written against the **current** `specs/<capability>/spec.md`, not against memory. Read it first; if the capability is new, say so.

Show the change to the user and ask:

```
I've created changes/<change-id>/ — proposal.md, tasks.md, delta specs. Does this plan look correct?
Reply YES to start, or tell me what to change.
```

## Phase 4 — Spec Annotation Pass (plannotator) + Revision Loop

Three different things happen here, in this order. Do not conflate them.

**1. Agent self-check** — run the A1–A7 rubric below yourself over `changes/<change-id>/` and append the findings to `proposal.md` under `## Annotations`. Findings, not decisions.

**2. Fresh-context spec critic** — one subagent attacks the change BEFORE any code exists (Ray's «грилл фичи», Osmani doubt-driven-development, Spec Kit `/analyze`). The context that wrote the spec cannot critique it — same rule as Phase 6. One `agents spawn --role review --title "review: spec critic <change-id>" --cwd <repo> --prompt-file <file> --report-path changes/<change-id>/reviews/spec-critic-pass<N>.md --provider deepseek --model deepseek-v4-flash` (same as every review launch, Phase 6; spawn `--deadline` defaults to 20m). Prompt: read proposal.md, tasks.md, the delta, the living specs and active decision-log rows; run A1–A7 plus spec-hole checks (missing requirement, ambiguous SHALL, untestable scenario, storage change without a Data design section, contract gap between tasks); bias disprove; findings in STE; write the rows to the pinned report file, then `agents report`; do not edit other files. Collect with `agents wait --ids <id>` + reading the report file; on deadline expiry `agents wait` has already closed the surface - no respawn, record the pass as not run. Close with `agents close --id <agent_id>` after consumption. Append its findings to `## Annotations` prefixed `spec-critic:`. Run once per revision that changes requirements; a typo-fix revision earns no new critic. No `agents` CLI → run the pass inline and write `specCritic: inline (no subagents)` in Annotations. Degraded mode is stated, never silent.

**2b. Convergence gate** (D023) — the revision loop below is bounded by these four rules. They live here only; `SKILL.md` and `review.md` do not repeat them.

(a) **Before spawning a critic, diff the artifact against the last pass and ask what changed.** A revision that only changes acceptance strings, greps, counts or wording earns **no new critic** — record `recheck: mechanical, no spawn` in `## Annotations`. Default when the class is ambiguous: anything NOT on that mechanical list counts as requirements-class.

(b) A requirements-changing revision earns **one** pass. After **two consecutive passes whose findings are all mechanical-class** (acceptance strings, greps, counts, wording) the loop stops and the remaining findings go to the user as a list — the BLOCK → user → `/fix` path.

(c) A recheck prompt names only the **failing check IDs** and forbids re-reporting settled findings.

(d) The pass count is recorded in `## Annotations`, one line per pass: `pass<N>: <n> findings, <mechanical|requirements>` — the cap is checkable from the artifact, not from chat memory.

**2c. Requirement semantics** (D024) — a check whose criterion is an **observable fact** is `required`; a check whose criterion is a **judgement** (effectiveness, readability, "would a reader forward this") is `optional` → `DEGRADE` → one row in `docs/known-debt.md`. No S1-S7 table is imported; `review.md` owns the optional→DEGRADE mechanics.

**2d. Prompt bounds** — the spec-critic prompt and the Phase 6 reviewer prompt both carry: "no command runs longer than 60 s (`timeout 60` or `gtimeout 60` if available - macOS has no `timeout` by default); no search
outside the repo; the brief or corpus excerpt you need is in the repo — ask for a copy instead of reading a path outside it".

**3. Human annotation gate (plannotator)** — open the spec for the user. Pick the first branch that applies:

- a `plannotator` tool is in your tool list → call it: `{action: "annotate", target: ["changes/<change-id>/proposal.md", "changes/<change-id>/tasks.md"], gate: true}`. Several files open as one review with one decision. It returns at once: **end your turn** and wait for the decision to arrive as a message. Do not poll, do not also run the CLI, do not reopen.
- no tool, but `plannotator` is on PATH → `plannotator annotate changes/<change-id>/proposal.md changes/<change-id>/tasks.md --gate --json` with a long timeout (it blocks until the user acts).
- neither → write one line, `plannotator unavailable: no tool, no CLI`, and continue with the manual loop. Never claim the pass ran.

On approval, append the proposal's `## Decisions` to `docs/decision-log.md`. Approval authority stays with the user (FPF A.21: review ≠ permission).

Annotation rubric (what the self-check flags):

- A1 — unmeasurable tasks: any task whose done-state cannot be checked objectively
- A2 — dependency order: task N uses output of task M but M is listed later
- A3 — Testing Strategy gap: a task without a matching test plan
- A4 — vague acceptance: criteria like "works well" instead of behavior
- A5 — decision conflict: Approach contradicts an existing `docs/adr/` decision or an `active` `docs/decision-log.md` row (name the row ID)
- A6 — scope leak: tasks that touch code outside the proposal's Context, or a task with no requirement in the delta
- A7 — refusal space: a task whose diff adds or changes a parser, a quote/path/encoding normalizer, or a permission/shape heuristic SHALL either name its limit class upfront or carry a differential property test against ground truth in the Testing Strategy. The named class is recorded on the task's own `tasks.md` line and shown to the user at the Phase 4 gate - naming a limit stays a user decision (D028/D029), never a line the implementer writes to itself. Ground truth is the real system (real bash/OS/parser), never the guard's own model. The corpus is a task artifact; each mismatch is triaged to acceptance OR to a user proposal under the class-fallback rule (`fix.md`). Example-only acceptance with neither corpus nor named class is a spec-hole: the refusal space is infinite, the acceptance space finite.

Annotations are appended to `proposal.md` under `## Annotations` (one line each, with the flagged task). The user's plannotator annotations feed the same revision loop.

### Revision Loop

1. Collect: your A1–A7 findings + the spec-critic findings + the user's plannotator annotations (if any) + user feedback.
2. Ask targeted follow-up questions to resolve each disagreement.
3. Rewrite the change.
4. Show it again and ask for approval.

Repeat until the user approves.

