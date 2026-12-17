# syntax=docker/dockerfile:1
# The Gleam compiler from its official release, checked against the checksums
# kept here, and Gleam's conventions, in an image that is only these files.
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS build

ARG TARGETARCH
ARG GLEAM_VERSION=1.19.2
# Of that release's archives. The release's own .sha256 files come from where
# the archives do, so they prove nothing about who put them there.
ARG GLEAM_SHA256_AMD64=2ba2afb66ca9f6dcc01a4a6e9169b6942963bad6483bec9571ddc078cfe6f41f
ARG GLEAM_SHA256_ARM64=d1d1a9d53f6b317c0563a4806873c8ccace54291ead023373728af379402d4f1

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /out/usr/local/bin /out/opt/gleam /tmp/dl

RUN set -eu; \
    case "$TARGETARCH" in \
      amd64) triple=x86_64-unknown-linux-musl; sum="$GLEAM_SHA256_AMD64" ;; \
      arm64) triple=aarch64-unknown-linux-musl; sum="$GLEAM_SHA256_ARM64" ;; \
      *) echo "unsupported TARGETARCH: $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    asset="gleam-v${GLEAM_VERSION}-${triple}.tar.gz"; \
    base="https://github.com/gleam-lang/gleam/releases/download/v${GLEAM_VERSION}"; \
    cd /tmp/dl; \
    curl -fsSL -o "$asset" "$base/$asset"; \
    echo "$sum  $asset" | sha256sum -c -; \
    tar -xzf "$asset" gleam; \
    install -m 0755 -o 0 -g 0 gleam /out/usr/local/bin/gleam; \
    cd /; rm -rf /tmp/dl; \
    [ "$(/out/usr/local/bin/gleam --version)" = "gleam ${GLEAM_VERSION}" ]

COPY --chmod=0644 CODING_STANDARDS.md /out/opt/gleam/CODING_STANDARDS.md
COPY --chmod=0644 skills/gleam-otp/SKILL.md /out/opt/gleam/skills/gleam-otp/SKILL.md
COPY --chmod=0644 skills/lustre-purity/SKILL.md /out/opt/gleam/skills/lustre-purity/SKILL.md
COPY --chmod=0644 skills/sql-squirrel-parrot/SKILL.md /out/opt/gleam/skills/sql-squirrel-parrot/SKILL.md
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
