# syntax=docker/dockerfile:1
# glassworks' agents and the skill they share, where Claude Code reads a user's own,
# in an image that is only these files.
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS build
COPY --chmod=0644 agents/ /out/home/agent/.claude/agents/
COPY --chmod=0644 skills/ /out/home/agent/.claude/skills/
# COPY gives the folders it creates the files' mode; a folder must be entered.
# Owned by the agent (uid 1000), as the gleam kit's rule is.
RUN chmod 755 /out/home /out/home/agent /out/home/agent/.claude /out/home/agent/.claude/agents \
    /out/home/agent/.claude/skills /out/home/agent/.claude/skills/glassworks-agents \
 && chown -R 1000:1000 /out/home/agent

FROM scratch
COPY --from=build /out/ /
