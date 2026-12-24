# syntax=docker/dockerfile:1
# Node.js with npm, npx and corepack from the official image, pinned by digest,
# copied into an image that is only these files.
ARG NODE_VERSION=24.22.1
ARG NODE_DIGEST=sha256:89c5244bc22a9bc3287d89ebc7e49b9cb5bb84cd40e6175ac3421d5a9f68b95a
FROM node:${NODE_VERSION}-trixie-slim@${NODE_DIGEST} AS node
ARG NODE_VERSION
# The digest's image must hold the release asked for.
RUN set -eu; \
    got="$(node --version)"; \
    if [ "$got" != "v$NODE_VERSION" ]; then echo "Node mismatch: image has $got, asked for v$NODE_VERSION" >&2; exit 1; fi; \
    mkdir -p /out/usr/local/bin /out/usr/local/lib /out/usr/local/include; \
    cp -a /usr/local/lib/node_modules /out/usr/local/lib/node_modules; \
    cp -a /usr/local/include/node /out/usr/local/include/node; \
    cd /usr/local/bin; \
    cp -a node npm npx corepack /out/usr/local/bin/

FROM scratch
COPY --from=node /out/ /
