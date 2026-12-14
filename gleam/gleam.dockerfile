# syntax=docker/dockerfile:1
# The Gleam compiler from its official release, checked against the release's
# checksum, and Gleam's conventions, in an image that is only these files.
FROM debian:trixie-slim AS build

ARG TARGETARCH
ARG GLEAM_VERSION=1.19.2
# Base64 PEM CA for TLS-inspecting proxies. Build stage only; never reaches the final image.
ARG BUILD_CA_B64=""

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*

RUN if [ -n "$BUILD_CA_B64" ]; then \
      echo "$BUILD_CA_B64" | base64 -d > /usr/local/share/ca-certificates/build-ca.crt \
      && update-ca-certificates; \
    fi

RUN mkdir -p /out/usr/local/bin /out/opt/gleam /tmp/dl

RUN set -eu; \
    case "$TARGETARCH" in \
      amd64) triple=x86_64-unknown-linux-musl ;; \
      arm64) triple=aarch64-unknown-linux-musl ;; \
      *) echo "unsupported TARGETARCH: $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    asset="gleam-v${GLEAM_VERSION}-${triple}.tar.gz"; \
    base="https://github.com/gleam-lang/gleam/releases/download/v${GLEAM_VERSION}"; \
    cd /tmp/dl; \
    curl -fsSL -o "$asset" "$base/$asset"; \
    curl -fsSL -o "$asset.sha256" "$base/$asset.sha256"; \
    sha256sum -c "$asset.sha256"; \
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
