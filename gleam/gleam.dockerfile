# syntax=docker/dockerfile:1
# The Gleam compiler and tarnish from their official releases, checked against the
# checksums kept here, and Gleam's conventions, in an image that is only these files.
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS build

ARG TARGETARCH
# The releases and the sha256 of their files: gleam.yaml has the values.
ARG GLEAM_VERSION
ARG GLEAM_SHA256_AMD64
ARG GLEAM_SHA256_ARM64

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*

ARG TARNISH_VERSION
ARG TARNISH_SHA256_AMD64
ARG TARNISH_SHA256_ARM64

COPY download.sh /tmp/download.sh
RUN mkdir -p /out/usr/local/bin /out/opt/gleam && sh /tmp/download.sh /out/usr/local/bin

COPY --chmod=0644 CODING_STANDARDS.md /out/opt/gleam/CODING_STANDARDS.md
COPY --chmod=0644 skills/gleam-otp/SKILL.md /out/opt/gleam/skills/gleam-otp/SKILL.md
COPY --chmod=0644 skills/lustre/SKILL.md /out/opt/gleam/skills/lustre/SKILL.md
# `gleam-cover` and its hook, which it compiles when run: this image has no Erlang.
COPY --chmod=0644 cover/gleam_cover.erl /out/opt/gleam/cover/gleam_cover.erl
COPY --chmod=0755 cover/gleam-cover /out/usr/local/bin/gleam-cover
# COPY gives the folders it creates the files' mode; a folder must be entered.
RUN chmod 755 /out/opt && chmod -R a+rX /out/opt/gleam
# The conventions as a Claude Code path-scoped user rule: frontmatter, then
# CODING_STANDARDS.md whole, made from the copy above. Owned by the agent (uid 1000).
RUN set -eu; \
    mkdir -p /out/home/agent/.claude/rules; \
    { printf '%s\n' '---' 'paths: ["**/*.gleam", "**/gleam.toml"]' '---'; \
      cat /out/opt/gleam/CODING_STANDARDS.md; \
    } > /out/home/agent/.claude/rules/gleam.md; \
    chmod 0644 /out/home/agent/.claude/rules/gleam.md; \
    chmod 755 /out/home /out/home/agent /out/home/agent/.claude /out/home/agent/.claude/rules; \
    chown -R 1000:1000 /out/home/agent

FROM scratch
COPY --from=build /out/ /
