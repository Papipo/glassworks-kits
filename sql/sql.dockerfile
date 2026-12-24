# syntax=docker/dockerfile:1
# sqlc and sqruff from their official releases, checked against the checksums
# kept here, the sqlite3 shell from Debian's packages, and the skill, in an image
# that is only these files.
ARG IMAGE_DIGEST
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS downloads
RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*

FROM downloads AS sqlc

ARG TARGETARCH
# The release and the sha256 of its program for each architecture: sql.yaml has
# the values. They are of the program, not of the archive it comes in, because
# those are the ones parrot holds and checks before it runs sqlc.
ARG SQLC_VERSION
ARG SQLC_SHA256_AMD64
ARG SQLC_SHA256_ARM64

# Only the program is read out of the archive, to a file named here, and
# nothing of it is used before its checksum matches.
RUN set -eu; \
    case "$TARGETARCH" in \
      amd64) sum="$SQLC_SHA256_AMD64" ;; \
      arm64) sum="$SQLC_SHA256_ARM64" ;; \
      *) echo "unsupported TARGETARCH: $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    mkdir -p /out/usr/local/bin /tmp/dl; \
    cd /tmp/dl; \
    curl -fsSL -o sqlc.tar.gz "https://downloads.sqlc.dev/sqlc_${SQLC_VERSION}_linux_${TARGETARCH}.tar.gz"; \
    tar -xzOf sqlc.tar.gz sqlc > sqlc; \
    echo "$sum  sqlc" | sha256sum -c -; \
    install -m 0755 -o 0 -g 0 sqlc /out/usr/local/bin/sqlc; \
    cd /; rm -rf /tmp/dl; \
    [ "$(/out/usr/local/bin/sqlc version)" = "v${SQLC_VERSION}" ]

COPY --chmod=0644 skills/sql-squirrel-parrot/SKILL.md /out/opt/sql/skills/sql-squirrel-parrot/SKILL.md
# COPY gives the folders it creates the files' mode; a folder must be entered.
RUN chmod 755 /out/opt && chmod -R a+rX /out/opt/sql

# sqruff runs here to say its version, as root: in a stage of its own, it can
# change nothing else that is shipped.
FROM downloads AS sqruff

ARG TARGETARCH
# These checksums are of the archives.
ARG SQRUFF_VERSION
ARG SQRUFF_SHA256_AMD64
ARG SQRUFF_SHA256_ARM64
RUN set -eu; \
    case "$TARGETARCH" in \
      amd64) arch=x86_64; sum="$SQRUFF_SHA256_AMD64" ;; \
      arm64) arch=aarch64; sum="$SQRUFF_SHA256_ARM64" ;; \
      *) echo "unsupported TARGETARCH: $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    mkdir -p /out/usr/local/bin /tmp/dl; \
    cd /tmp/dl; \
    curl -fsSL -o sqruff.tar.gz "https://github.com/quarylabs/sqruff/releases/download/v${SQRUFF_VERSION}/sqruff-linux-${arch}-musl.tar.gz"; \
    echo "$sum  sqruff.tar.gz" | sha256sum -c -; \
    tar -xzOf sqruff.tar.gz sqruff > sqruff; \
    install -m 0755 -o 0 -g 0 sqruff /out/usr/local/bin/sqruff; \
    cd /; rm -rf /tmp/dl; \
    said="$(/out/usr/local/bin/sqruff --version)"; \
    [ "${said##* }" = "$SQRUFF_VERSION" ]

# The sandbox's own image, so that apt works out which packages it lacks.
FROM docker.io/sbx/claude@${IMAGE_DIGEST} AS sqlite
USER root

# Debian's archive as it was at this time: sql.yaml has the value.
ARG SNAPSHOT

COPY debian.sh /tmp/debian.sh

RUN set -eu; \
    export DEBIAN_FRONTEND=noninteractive LC_ALL=C; \
    sh /tmp/debian.sh prepare; \
    apt-get update; \
    apt-get install -y --no-install-recommends sqlite3; \
    sh /tmp/debian.sh collect sql; \
    [ -x /out/usr/bin/sqlite3 ]

FROM scratch
COPY --from=sqlc /out/ /
COPY --from=sqruff /out/usr/local/bin/sqruff /usr/local/bin/sqruff
COPY --from=sqlite /out/ /
