# skills — Claude Code instructions

This repo holds pi skills and the generated Claude Code port of each one.

## Install (copies the port into ~/.claude)

    bin/setup

`bin/setup` checks the runtime, prints the install command for every `MISSING` tool, and copies the port into `~/.claude`. Install the missing tools, then run it again. `bin/setup --check` touches nothing.

Required: `git` and the `claude` CLI. Everything else is optional: the flow degrades, it does not break.

After install, in any repo: `/spec <task>`, `/build <change-id>`, `/ship-change <change-id>`, `/fix <change-id>`.

## Editing

`skills/<name>/` is the source of truth. `ports/claude/` is generated — never edit it by hand. Run `bin/port-skills` after changing a skill, then read `git diff ports/`.