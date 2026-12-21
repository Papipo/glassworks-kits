# glassworks kit

The agents of glassworks' runs and interactive sessions, in `agents/`, defined only here. Each one's header says what it does, its model and its tools. In a sandbox they are in `~/.claude/agents`, where Claude Code reads a user's own. Outside one, glassworks' `bin/setup-user` installs them there from `main`, so a change here runs on the owner's machine too: `test/run.sh` refuses a header that asks for more than a name, a description, a model, an effort and tools.
