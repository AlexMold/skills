---
description: plan-first Remediation Loop - one RED/GREEN pair per finding, re-run only the blocking reviewers
argument-hint: <change-id>
---

Read `.claude/skills/plan-first/SKILL.md`, then `references/fix.md` and `references/review.md`, and run the Remediation Loop for `changes/$ARGUMENTS`.

Take findings by check ID, one task per finding, each fix with a test that fails without it. Stop at cycle 2 BLOCK (escalate) and cycle 3 (hand to the human). Never mark a task `[x]` to end the loop.
