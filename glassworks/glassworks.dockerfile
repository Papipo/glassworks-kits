# syntax=docker/dockerfile:1
# glassworks' agents, where Claude Code reads a user's own, the skill they share and
# the skills tdd and diagnosing-bugs, in an image that is only these files.
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS build
COPY --chmod=0644 agents/ /out/home/agent/.claude/agents/
COPY --chmod=0644 skills/glassworks-agents/SKILL.md /out/opt/glassworks/skills/glassworks-agents/SKILL.md
COPY --chmod=0644 skills/tdd/ /out/opt/glassworks/skills/tdd/
COPY --chmod=0644 skills/diagnosing-bugs/ /out/opt/glassworks/skills/diagnosing-bugs/
# COPY gives the folders it creates the files' mode; a folder must be entered.
# The agents are owned by the agent (uid 1000), as the gleam kit's rule is.
RUN chmod 755 /out/home /out/home/agent /out/home/agent/.claude /out/home/agent/.claude/agents /out/opt \
 && chmod -R a+rX /out/opt/glassworks \
 && chown -R 1000:1000 /out/home/agent

FROM scratch
COPY --from=build /out/ /
