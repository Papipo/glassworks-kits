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

FROM scratch
COPY --from=otp /out/ /
