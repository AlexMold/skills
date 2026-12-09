---
name: plan-first
description: Spec-first development - analyze, frontier clarification rounds (general to specific), change in changes/ with a delta against the living spec in specs/, approval, implement with tests, review gates, converge, merge and archive, ADR for decisions. Use for "plan-first", "/spec", "/build", "/ship-change", "/fix", or any non-trivial feature, refactor or fix that needs a written plan before code.
---

# Plan-First Workflow (Spec-First, Spec Kit-aligned)

Cycle aligned with 2026 SoTA: GitHub Spec Kit (specify → plan → tasks → implement → converge), Addy Osmani's agent-skills (review personas, ADR discipline, anti-rationalization), FPF (A.7 description vs system, A.21 review gates) and the OpenSpec-style `specs/` + `changes/` delta layout.
`specify → plan → implement → review → converge`. The human reviews the output of EVERY phase.
Artifacts live after the task: living spec in `specs/`, the change and its archive in `changes/`, decisions in `docs/decision-log.md` and `docs/adr/`.

Port note (Claude Code): reviewers and the implementer run as **fresh `claude -p` processes** via `scripts/review.sh` and `scripts/build-run.sh`; the Task tool may replace them. Nothing here depends on another agent runtime, a multiplexer or a registry.

## Artifacts

Two different truths, never mixed (FPF A.7: a system is not its description):

```text
specs/<capability>/spec.md        # LIVING TRUTH: how the system behaves now
changes/<change-id>/
  proposal.md                     # why, what changes, approach, decisions
  tasks.md                        # ordered tasks, testing strategy, checkpoints
  specs/<capability>/spec.md      # DELTA: ADDED / MODIFIED / REMOVED requirements
changes/archive/<YYYY-MM-DD>-<change-id>/   # the same folder, moved here at converge
docs/decision-log.md
docs/adr/
docs/known-debt.md               # open optional findings, one row per DEGRADE
```

- `specs/` answers "what does the system do". It changes **only** when a change is archived (Phase 7).
- `changes/<id>/` answers "what are we about to do". The approved **change** is the source of truth for the work in flight.
- One capability = one directory. A change may touch several capabilities; each gets its own delta file.
- Legacy flat files `specs/<feature>.md` from before this layout: leave them where they are, they are archived plans. Never delete or move them, and never copy their intentions into `specs/` as facts — a plan describes intent, the living spec describes verified behavior.
- A legacy flat file that still has **unchecked tasks** is in-flight work, not an archive. `/build` will not find it under `changes/`. Name it to the user and offer to split it into `changes/<id>/` (proposal + tasks) before continuing — never silently ignore it.
- If `changes/<id>/tasks.md` already holds unchecked tasks for **different** work, stop and ask. Those tasks may be mid-build in another session.

## Rules

- NEVER write code, create files, or run commands before the change is approved.
- NEVER assume missing information. Ask instead.
- NEVER skip phases. Follow them in order.
- A wrapper command (`/spec`, `/build`, `/ship-change`, `/fix`) scopes the run to its phases. State passes through files — task checkboxes, decision log, ADRs — not chat history. Do not redo a phase whose artifact is already approved.
- NEVER go off-change. New work discovered during execution → append to `tasks.md` under `## Discovered Tasks` and ask for approval.
- The approved change is the source of truth for the work. If code and change diverge, the change wins until the user says otherwise. `specs/` is the source of truth for current behavior.
- Review personas (Phase 6) never get stuck mid-review: each check is either evaluated, marked `notRun`, or marked `notApplicable` explicitly. No silent skips.
- **Scratch hygiene**: at change start ensure `.gitignore` carries `changes/**/reviews/scratch*/` (the `*` covers `scratch-*` siblings; reviewer scratch is ignored evidence, not a change artifact). Commit explicit paths in ANY commit of the run, never a broad form - not `git add changes/<id>/`, not `git add -A`, not `git commit -am` (the 83,729-file incident).
- A KEY decision is written to the decision log the moment it is taken. An unlogged decision does not exist for review.
- A `DEGRADE` verdict writes one row per optional finding into `docs/known-debt.md` (`| check | task | finding | verdict |`), whichever phase produced it. Optional findings are not fixed in the loop; a fix needs the user's word. Whoever closes a debt deletes its row, and `/spec` reads the file.
- **Spawner kills**: every process you start is yours to collect - a `claude -p` run (or subagent) is done only when its report file exists AND you have read it. Never kill or discard before reading: an unread report is a lost finding. `scripts/review.sh` writes the report itself; a non-zero exit means the pass did NOT run and must be recorded as `notRun`, never as PASS.

## Anti-rationalization

Every row is an excuse this skill has actually produced (01-12-2026). Catch yourself thinking one → do the right column instead.

| The excuse | What is actually true |
|---|---|
| "This task is trivial, I'll review it myself in this context" | Your context wrote the diff. A reviewer sharing your assumptions is not a review. Spawn the fresh context anyway. |
| "plannotator seems unavailable, I'll skip it quietly" | Write `plannotator unavailable: no tool, no CLI`, then continue. A silent skip is a lie about what ran. |
| "The reviewer didn't start, so inline mode it is" | A failed launch is not a fallback. Check the exit code and the report file; only a broken `claude` CLI justifies `reviewedBy: inline`, and the header must say so. |
| "Tests after the logic works" | The Testing Strategy is part of the task. Untested behavior is a claim, not a completed task. |
| "Small task, no checkpoint needed" | Checkpoints are every 2-3 tasks by count, not by feeling. |
| "The decision is obvious, no log row" | Obvious to you, today. The reviewer in a fresh context has only the log. Write the row. |
| "The test for this guard goes in the next cycle" | A guard without a test is the same finding still open (`fix.md`). One RED/GREEN pair per finding, same cycle. |
| "The optional finding is cheap, I'll fix it too" | Optional findings go to `docs/known-debt.md`, not into the loop. Each extra pass costs a review cycle; the user asks when they want it. |
| "The gate log line is close enough, I'll retype the count" | Counts are pasted from the command output. The log is append-only and the pasted line is the truth - a hand-typed number is a T1 finding. |
| "The change is stale, the code is what matters" | The change wins until the user says otherwise. Amend it, don't route around it. |
| "One more small fix outside the change, it's harmless" | That is a Discovered Task. Stop, append, ask. |
| "I'll update specs/ as I implement, it's faster" | `specs/` is what the system does, not what you intend. It changes only at Phase 7, from verified behavior. |
| "The gate log is green, T1 passes" | A log is evidence only at its commit. Check `gates@<commit>` against the reviewed diff; a stale log means run the suite. |
| "No graph config, C10/C11 quietly notApplicable" | notApplicable is a visible row PLUS the adoption offer, not silence. A config gap is named, never hidden. |
| "The default model is fine for review too" | The review decision names the reviewer model (`REVIEW_MODEL`, default `sonnet`). Omitting `--model` silently reverts the decision. |
| "One round of questions is enough, I'll infer the rest" | An inference over an unsettled prerequisite is an unlogged decision. Ask the frontier round; unsettled blocks Phase 3. |
| "The plan is clear, I'll code it in this context" | Phase 5 belongs to the implementer agent: a fresh reader of the artifacts catches tacit gaps, and planner-tier tokens are not spent on routine coding. |
| "The reviewer is still running, I'll read it later" | Later never comes; the report file is the only truth. Collect and read in the same turn, then stop the process if it is stuck. |
| "I remember the rubric, no need to re-read the reference" | Memory of a file is not the file; parts drift. Read the referenced part before acting on it. |
| "The file I need is outside the repo, I'll just grep for it" | Copy it into the repo, then read the copy. A reviewer that reaches outside the repo stalls on a human approval, or reads the wrong thing. |
| "I'll stub it to see green, real code later" | A stub that satisfies the tests is a mock implementation, not the task (C13). Red-green means real behavior. |
| "Green is green, I'll tweak the test to match" | A test edited without a spec basis is a broken oracle (T5); the red evidence makes the tweak visible. |
| "The spec is clear, I'll critique it myself" | The context that wrote the spec shares its blind spots. Spawn the fresh-context spec critic anyway (Phase 4). |

## Decision Log (`docs/decision-log.md`)

One append-only ledger of KEY decisions already taken. It is review input, not documentation: every persona reads it and checks the diff against it.

- Read it in Phase 1, before proposing anything. Create it on the first key decision if it does not exist.
- KEY = architecture, tech/dependency choice, API or data contract, a rejected alternative with future cost, a scope boundary. Trivial choices get no row.
- Append the row **when the decision is made** — a Phase 2 answer, spec approval, an approved Discovered Task — not batched at the end.
- Never rewrite a row. To change a decision: add a new row and set the old Status to `superseded by D00N`.
- Only the user decides. An agent proposal is not a row until the user accepts it.

Format — one row per decision, IDs sequential, newest last:

```markdown
# Decision Log

| ID | Date | Decision | Why | Source | Status |
|----|------|----------|-----|--------|--------|
| D001 | 2026-12-01 | <what was chosen> → [ADR 0001](adr/0001-<title>.md) | <one line> | user / spec approval / discovered-task approval | active |
```

`Status` is `active` or `superseded by D00N`. Reviewers aggregate only `active` rows. The ADR link is added in Phase 8 when the decision earns one; omit it otherwise.

## Phase map and loading

The phases live in reference files, one level deep (progressive disclosure: parent = rules needed on every run, parts = detail loaded per run). Read this file always, then only the parts your run needs:

| Run | Read |
|---|---|
| `/spec` (Phases 1-4) | `references/spec.md` |
| `/build` (Phases 5-6) | `references/build.md` + `references/review.md` |
| `/ship-change` (Phases 7-8) | `references/ship.md` + `references/review.md` |
| `/fix` (Remediation) | `references/fix.md` + `references/review.md` |
| whole cycle in one session | all five parts, in order |

Rubrics, launch mechanics and report format have ONE source: `references/review.md`. Never copy them into another part or paste them from memory - read the file. Other skills may reuse a part by path.

