# syntax=docker/dockerfile:1
# sqlc and sqruff from their official releases, checked against the checksums
# kept here, the sqlite3 shell from the packages of the distribution the sandbox
# is made of, and the skill, in an image that is only these files.
ARG UBUNTU_DIGEST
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

FROM ubuntu:26.04@${UBUNTU_DIGEST} AS sqlite

# Ubuntu's archive as it was at this time: sql.yaml has the value. apt checks
# every package against the archive's signature.
ARG SNAPSHOT

# What the image had is written down first.
RUN dpkg-query -W -f '${binary:Package} ${Version}\n' | sort > /tmp/image

# The snapshots are served over https, and this image has no certificates. The
# file comes from another stage: installing them here, from the live archive,
# could change packages the image had.
COPY --from=downloads /etc/ssl/certs/ca-certificates.crt /tmp/ca-certificates.crt

# The files of the packages that sqlite3 brings and the image didn't have,
# without their documentation. The packages the image had, such as the C library,
# stay as the sandbox has them.
RUN set -eu; \
    dpkg-query -W -f '${binary:Package}\n' | sort > /tmp/had; \
    # Without the error mode, an index that fails to download is only a warning,
    # and older packages would be installed.
    apt-get -o APT::Snapshot="$SNAPSHOT" -o Acquire::https::CAInfo=/tmp/ca-certificates.crt -o APT::Update::Error-Mode=any update; \
    ls /var/lib/apt/lists | grep -q "^snapshot\.ubuntu\.com_ubuntu_${SNAPSHOT}_"; \
    apt-get -o APT::Snapshot="$SNAPSHOT" -o Acquire::https::CAInfo=/tmp/ca-certificates.crt install -y --no-install-recommends sqlite3; \
    dpkg-query -W -f '${binary:Package} ${Version}\n' | sort > /tmp/after; \
    # A package the image had must stay at its version: one that changed means
    # the snapshot is not of the image's time, and what is copied out would be
    # built for another version of it than the sandbox has.
    cut -d' ' -f1 /tmp/after | sort > /tmp/has; \
    if comm -23 /tmp/image /tmp/after | grep .; then echo "the snapshot changes packages of the image" >&2; exit 1; fi; \
    comm -13 /tmp/had /tmp/has > /tmp/added; \
    mkdir -p /out/opt/sql; \
    xargs dpkg -L < /tmp/added | grep '^/' | sort -u | while read -r file; do \
      case "$file" in \
        /usr/share/doc/*|/usr/share/man/*|/usr/share/info/*|/usr/share/lintian/*|/usr/share/bug/*|/usr/share/locale/*) continue ;; \
      esac; \
      if [ -L "$file" ] || [ -f "$file" ]; then \
        # /lib and its like are links into /usr, here and in the sandbox: a
        # folder of that name in the kit would take a link's place.
        top="/$(echo "$file" | cut -d/ -f2)"; \
        if [ -L "$top" ]; then echo "under a link: $file" >&2; exit 1; fi; \
        cp -a --parents "$file" /out; \
      fi; \
    done; \
    [ -x /out/usr/bin/sqlite3 ]; \
    xargs dpkg-query -W -f '${binary:Package} ${Version}\n' < /tmp/added > /out/opt/sql/packages; \
    chmod 755 /out/opt /out/opt/sql; \
    chmod 644 /out/opt/sql/packages

FROM scratch
COPY --from=sqlc /out/ /
COPY --from=sqruff /out/usr/local/bin/sqruff /usr/local/bin/sqruff
COPY --from=sqlite /out/ /
