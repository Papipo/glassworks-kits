# syntax=docker/dockerfile:1
# Erlang/OTP and rebar3 from the official image, pinned by digest, copied into
# an image that is only these files.
ARG OTP_VERSION=29
ARG OTP_DIGEST=sha256:2110a9edc88a9788c07069e78fab3662fc91477b7902433a8b8bad9c852b0d1b
FROM erlang:${OTP_VERSION}-slim@${OTP_DIGEST} AS otp
ARG OTP_VERSION
# The digest's image must hold the OTP release asked for.
RUN set -eu; \
    got="$(erl -noshell -eval 'io:put_chars(erlang:system_info(otp_release)), halt().')"; \
    if [ "$got" != "$OTP_VERSION" ]; then echo "OTP mismatch: image has $got, asked for $OTP_VERSION" >&2; exit 1; fi; \
    mkdir -p /out/usr/local/lib /out/usr/local/bin; \
    cp -a /usr/local/lib/erlang /out/usr/local/lib/erlang; \
    cd /usr/local/bin; \
    cp -a erl erlc escript epmd rebar3 /out/usr/local/bin/; \
    for f in /usr/lib/*/libsctp.so.1*; do \
        mkdir -p "/out$(dirname "$f")"; \
        cp -a "$f" "/out$f"; \
    done

COPY --chmod=0644 skills/otp-supervision-tree/SKILL.md /out/opt/erlang/skills/otp-supervision-tree/SKILL.md
COPY --chmod=0644 skills/otp-workers/SKILL.md /out/opt/erlang/skills/otp-workers/SKILL.md
COPY --chmod=0644 skills/otp-applications-and-releases/SKILL.md /out/opt/erlang/skills/otp-applications-and-releases/SKILL.md
# COPY gives the folders it creates the files' mode; a folder must be entered.
RUN chmod 755 /out/opt && chmod -R a+rX /out/opt/erlang

# rebar3's plugin that compiles the C of a package, such as a database driver.
# rebar3 fetches it from hex on every clean build; from here, it fetches nothing.
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS plugin

# The plugin's version and the sha256 of its tarball on hex: erlang.yaml has the values.
ARG PC_VERSION
ARG PC_SHA256

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*

RUN set -eu; \
    mkdir -p /tmp/dl /out/opt/erlang/rebar3/checkouts/pc; \
    cd /tmp/dl; \
    curl -fsSL -o pc.tar "https://repo.hex.pm/tarballs/pc-${PC_VERSION}.tar"; \
    echo "$PC_SHA256  pc.tar" | sha256sum -c -; \
    tar -xf pc.tar contents.tar.gz; \
    tar -xzf contents.tar.gz --no-same-owner --no-same-permissions -C /out/opt/erlang/rebar3/checkouts/pc; \
    cd /; rm -rf /tmp/dl; \
    grep -q "{vsn, *\"${PC_VERSION}\"}" /out/opt/erlang/rebar3/checkouts/pc/src/pc.app.src; \
    chmod 755 /out/opt /out/opt/erlang; \
    chmod -R a+rX,go-w /out/opt/erlang/rebar3
# rebar3 takes a plugin from this folder before it asks hex, in every project of
# the agent (uid 1000): its global configuration says where the folder is.
RUN set -eu; \
    mkdir -p /out/home/agent/.config/rebar3; \
    echo '{checkouts_dir, "/opt/erlang/rebar3/checkouts"}.' > /out/home/agent/.config/rebar3/rebar.config; \
    chmod 0644 /out/home/agent/.config/rebar3/rebar.config; \
    chmod 755 /out/home /out/home/agent /out/home/agent/.config /out/home/agent/.config/rebar3; \
    chown -R 1000:1000 /out/home/agent

FROM scratch
COPY --from=otp /out/ /
COPY --from=plugin /out/ /
