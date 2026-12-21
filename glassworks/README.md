# glassworks kit

The agents of glassworks' runs and interactive sessions, in `agents/`, defined only here. In a sandbox they are in `~/.claude/agents`, where Claude Code reads a user's own. Outside one, glassworks' `bin/setup-user` installs them there from `main`.

| agent | does | model | edits files |
|---|---|---|---|
| `implementer` | builds a ticket, or fixes a review's findings, and commits | Opus, medium effort | yes |
| `reviewer` | compares a change with its ticket and its spec | Opus, medium effort | no |
| `security-reviewer` | looks for security holes in a change | Opus, medium effort | no |
| `scout` | finds files, code or facts | Haiku | no |
| `planner` | plans a change before it is written | Opus, medium effort | no |
| `chores` | does work with no decision in it, such as running the checks | Haiku | yes |

None pushes or writes on GitHub.
