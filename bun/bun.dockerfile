# syntax=docker/dockerfile:1
# Bun from the official image, pinned by digest, copied into an image that is
# only these files.
ARG BUN_VERSION=1.2.22
ARG BUN_DIGEST=sha256:565aef85d12081f23556518b9197aaf7470c3c4fef9c20c1dad47b7214568a9e
FROM oven/bun:${BUN_VERSION}-slim@${BUN_DIGEST} AS bun
ARG BUN_VERSION
# The digest's image must hold the release asked for.
RUN set -eu; \
    got="$(bun --version)"; \
    if [ "$got" != "$BUN_VERSION" ]; then echo "Bun mismatch: image has $got, asked for $BUN_VERSION" >&2; exit 1; fi; \
    mkdir -p /out/usr/local/bin; \
    cp "$(readlink -f /usr/local/bin/bun)" /out/usr/local/bin/bun; \
    chmod 0755 /out/usr/local/bin/bun; \
    ln -s bun /out/usr/local/bin/bunx

FROM scratch
COPY --from=bun /out/ /
