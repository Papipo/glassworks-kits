# syntax=docker/dockerfile:1
# The Gleam compiler and tarnish from their official releases, checked against the
# checksums kept here, and Gleam's conventions, in an image that is only these files.
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS build

ARG TARGETARCH
# The release and the sha256 of its two archives: gleam.yaml has the values.
# The release's own .sha256 files come from where the archives do, so they
# prove nothing about who put them there.
ARG GLEAM_VERSION
ARG GLEAM_SHA256_AMD64
ARG GLEAM_SHA256_ARM64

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

# A stage of its own, so that a change to the conventions downloads nothing again.
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS tarnish

ARG TARGETARCH
# The release and the sha256 of its two programs: gleam.yaml has the values.
ARG TARNISH_VERSION
ARG TARNISH_SHA256_AMD64
ARG TARNISH_SHA256_ARM64

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*

# The asset's name holds the OTP it was built with, which a new release may change.
RUN set -eu; \
    case "$TARGETARCH" in \
      amd64) arch=amd64; sum="$TARNISH_SHA256_AMD64" ;; \
      arm64) arch=aarch64; sum="$TARNISH_SHA256_ARM64" ;; \
      *) echo "unsupported TARGETARCH: $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    mkdir -p /out/usr/local/bin /tmp/dl; \
    cd /tmp/dl; \
    curl -fsSL -o tarnish "https://tangled.org/renatillas.dev/tarnish/tags/v${TARNISH_VERSION}/download/tarnish-${arch}-linux-otp-29.1.1"; \
    echo "$sum  tarnish" | sha256sum -c -; \
    install -m 0755 -o 0 -g 0 tarnish /out/usr/local/bin/tarnish

FROM scratch
COPY --from=build /out/ /
COPY --from=tarnish /out/usr/local/bin/tarnish /usr/local/bin/tarnish
