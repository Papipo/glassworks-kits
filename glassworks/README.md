# glassworks kit

The agents of glassworks' runs and interactive sessions, in `agents/`, and the skill `skills/glassworks-agents` with what they are all told, which each preloads. They are defined only here: a sandbox gets them in `~/.claude/agents` and `~/.claude/skills`, where Claude Code reads a user's own, and glassworks' `bin/setup-user` installs them there on the owner's machine, from the main branch of glassworks-kits. `test/glassworks.sh` limits what their headers may ask for, and keeps their texts to plain ASCII without commands Claude would run.

## What they don't stop

- A project's own `.claude/agents` comes first: its file of the same name replaces an agent. The rule glassworks installs has a session tell the owner.
- In a sandbox the agent owns `~/.claude`, settings and hooks included, can write with `sudo` in `/opt`, where the reviewer reads standards from, and a branch can bring its own `.claude/`. Keeping a run's reviews out of the implementer's reach is the orchestrator's: [The orchestrator](https://github.com/Papipo/glassworks/issues/20).
- The agents keep off GitHub, and the planner and the two reviewers change nothing, only because they are told to.
