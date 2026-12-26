# glassworks kit

The agents of glassworks' runs and interactive sessions, in `agents/`, and the skill `skills/glassworks-agents` with what they are all told, which each preloads. They are defined only here: a sandbox gets them in `~/.claude/agents` and `~/.claude/skills`, where Claude Code reads a user's own, and glassworks' `bin/setup-user` installs them there on the owner's machine, from the main branch of glassworks-kits. `test/glassworks.sh` limits what the headers of the kit's agents and skills may ask for, lists the skills' files, and keeps every text to plain ASCII without commands Claude would run.

## The copied skills

`skills/tdd` and `skills/diagnosing-bugs`, which the implementer loads by name, are copies from version 1.3.1 of the plugin [`mattpocock-skills`](https://github.com/mattpocock/skills), under the MIT licence: each folder holds its notice as `LICENSE`. Only sandboxes get them: `bin/setup-user` leaves them out. They differ from the plugin's in two ways:

- Arrows are written `->`, the multiplication sign `x`, and the dash between two numbers `-`, to keep to ASCII.
- Each skill's `agents/openai.yaml`, for another vendor's tool, and `diagnosing-bugs/scripts/hitl-loop.template.sh`, which needs a person at the terminal, are left out. The text of `diagnosing-bugs` still names that script.

To update a copy, put the new version's files over it, `LICENSE` included, make the same two changes, and review the diff as instructions the implementer will follow. Then set the version here, and `skill_files` in `test/glassworks.sh` if the files' names changed.

## What they don't stop

- A project's own `.claude/agents` comes first: its file of the same name replaces an agent. The rule glassworks installs has a session tell the owner.
- In a sandbox the agent owns `~/.claude`, settings and hooks included, can write with `sudo` in `/opt`, where the reviewer reads standards from, and a branch can bring its own `.claude/`. Keeping a run's reviews out of the implementer's reach is the orchestrator's: [The orchestrator](https://github.com/Papipo/glassworks/issues/20).
- The agents keep off GitHub, and the planner and the two reviewers change nothing, only because they are told to.

## gitleaks

`gitleaks`, from its official release, in `/usr/local/bin`: glassworks' own secrets check runs it, and a sandbox can't download it. Set the args `gitleaksVersion`, `gitleaksSha256Amd64` and `gitleaksSha256Arm64` together.
