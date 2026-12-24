# syntax=docker/dockerfile:1
# gcc and the C library's headers, from the packages of the distribution the
# sandbox is made of, copied into an image that is only their files. A compiler
# from another distribution would bring headers for another C library than the
# one programs run on here.
ARG UBUNTU_DIGEST
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS certificates

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/*

FROM ubuntu:26.04@${UBUNTU_DIGEST} AS build

# Ubuntu's archive as it was at this time: c.yaml has the value. apt checks
# every package against the archive's signature.
ARG SNAPSHOT

# What the image had is written down first.
RUN dpkg-query -W -f '${binary:Package} ${Version}\n' | sort > /tmp/image

# The snapshots are served over https, and this image has no certificates. The
# file comes from another stage: installing them here, from the live archive,
# could change packages the image had.
COPY --from=certificates /etc/ssl/certs/ca-certificates.crt /tmp/ca-certificates.crt

# The files of the packages that the two bring and the image didn't have,
# without their documentation. The packages the image had, such as the C library
# itself, stay as the sandbox has them.
RUN set -eu; \
    dpkg-query -W -f '${binary:Package}\n' | sort > /tmp/had; \
    # Without the error mode, an index that fails to download is only a warning,
    # and older packages would be installed.
    apt-get -o APT::Snapshot="$SNAPSHOT" -o Acquire::https::CAInfo=/tmp/ca-certificates.crt -o APT::Update::Error-Mode=any update; \
    ls /var/lib/apt/lists | grep -q "^snapshot\.ubuntu\.com_ubuntu_${SNAPSHOT}_"; \
    apt-get -o APT::Snapshot="$SNAPSHOT" -o Acquire::https::CAInfo=/tmp/ca-certificates.crt install -y --no-install-recommends gcc libc6-dev; \
    dpkg-query -W -f '${binary:Package} ${Version}\n' | sort > /tmp/after; \
    # A package the image had must stay at its version: one that changed means
    # the snapshot is not of the image's time, and what is copied out would be
    # built for another version of it than the sandbox has.
    cut -d' ' -f1 /tmp/after | sort > /tmp/has; \
    if comm -23 /tmp/image /tmp/after | grep .; then echo "the snapshot changes packages of the image" >&2; exit 1; fi; \
    comm -13 /tmp/had /tmp/has > /tmp/added; \
    mkdir -p /out/opt/c /out/usr/local/bin; \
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
    [ -x /out/usr/bin/gcc ]; \
    ln -s /usr/bin/gcc /out/usr/local/bin/cc; \
    xargs dpkg-query -W -f '${binary:Package} ${Version}\n' < /tmp/added > /out/opt/c/packages; \
    du -sm /out | cut -f1 > /out/opt/c/megabytes; \
    chmod 755 /out/opt /out/opt/c; \
    chmod 644 /out/opt/c/packages /out/opt/c/megabytes

FROM scratch
COPY --from=build /out/ /
