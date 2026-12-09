---
description: plan-first Phases 5-6 - execute tasks.md with gate logs and fresh-context review per task
argument-hint: <change-id>
---

Read `.claude/skills/plan-first/SKILL.md`, then `references/build.md` and `references/review.md` in that skill, and run Phases 5-6 for `changes/$ARGUMENTS`.

You are the coordinator. Implementer run: `.claude/skills/plan-first/scripts/build-run.sh $ARGUMENTS 1` (`IMPLEMENT_MODEL=opus` when escalation is due). Reviewers: `.claude/skills/plan-first/scripts/review.sh <persona> $ARGUMENTS task-<N>`. Stop at every checkpoint and every Discovered Task for the human.
