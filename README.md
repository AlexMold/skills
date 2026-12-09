# skills

Pi skills, plus the Claude Code ports generated from them. One source per skill, one generated copy per runtime.

## Layout

```
skills/plan-first/            source of truth (pi): SKILL.md, references/, port-to-claude.sh
ports/claude/.claude/         generated Claude Code port (do not edit by hand)
  skills/plan-first/          SKILL.md, references/, scripts/review.sh, scripts/build-run.sh
  commands/                   /spec, /build, /ship-change, /fix
bin/port-skills               skills/* -> ports/claude
bin/install-claude-skills     ports/claude/.claude -> ~/.claude
```

`ports/` is committed so the diff of a port is reviewable: edit the pi skill, run `bin/port-skills`, read `git diff ports/`.

## Use with Claude Code

```bash
git clone git@github.com:AlexMold/skills.git
cd skills
bin/install-claude-skills          # copies into ~/.claude/skills + ~/.claude/commands
```

Then, in any repo: `claude`, and `/spec <task>`, `/build <change-id>`, `/ship-change <change-id>`, `/fix <change-id>`.

Reviewer and implementer runs are fresh `claude -p` processes started by `scripts/review.sh` and `scripts/build-run.sh`.

## Use with pi

`skills/plan-first` is a normal pi skill. Point the harness at it:

```bash
ln -s "$PWD/skills/plan-first" ~/.pi/agent/skills/plan-first
```

## Change a skill

```bash
# edit skills/plan-first/...
bin/port-skills                    # regenerate ports/claude
bin/install-claude-skills          # refresh the local Claude copy
git add -A && git commit -m "feat(plan-first): ..."
```

The porter patches pi-only text into the Claude runtime (`agents` CLI -> `claude -p`, pi model names -> Claude aliases, `/ship` -> `/ship-change` because Claude Code ships a built-in `/ship`). If the source text drifts past a patch anchor, it aborts and names the file and the anchor - never a half-port.

## Requirements

`bash`, `python3` (patch step), `git`. The generated runners need the `claude` CLI.