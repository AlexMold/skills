# skills

Pi skills, plus the Claude Code ports generated from them. One source per skill, one generated copy per runtime.

## Layout

```
skills/plan-first/            source of truth (pi): SKILL.md, references/, port-to-claude.sh
ports/claude/.claude/         generated Claude Code port (do not edit by hand)
  skills/plan-first/          SKILL.md, references/, scripts/review.sh, scripts/build-run.sh
  commands/                   /spec, /build, /ship-change, /fix
bin/setup                     runtime check + install
bin/port-skills               skills/* -> ports/claude
bin/install-claude-skills     ports/claude/.claude -> ~/.claude
```

`ports/` is committed so the diff of a port is reviewable: edit the pi skill, run `bin/port-skills`, read `git diff ports/`.

## Setup

```bash
git clone git@github.com:AlexMold/skills.git && cd skills
bin/setup                 # check the runtime, then copy the port into ~/.claude
```

`bin/setup --check` touches nothing.

**If you are an agent:** run `bin/setup`. For every `MISSING` line, run the command it prints, then re-run `bin/setup`. `optional` lines are not blockers.

Really required: `git` and the `claude` CLI. Everything else degrades cleanly - `python3` only for `bin/port-skills`, `timeout`/`gtimeout` only tightens the reviewer command bound, plannotator falls back to plain chat approval, and `strykerjs` / `dependency-cruiser` / `ast-grep` / `knip` are project gates that the review records as `notApplicable` when absent.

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

