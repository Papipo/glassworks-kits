# syntax=docker/dockerfile:1
# gcc and the C library's headers from Debian's packages, in an image that is
# only these files.
ARG IMAGE_DIGEST

# The sandbox's own image, so that apt works out which packages it lacks, and the
# headers are those of the C library that programs run on.
FROM docker.io/sbx/claude@${IMAGE_DIGEST} AS build
USER root

# Debian's archive as it was at this time: c.yaml has the value.
ARG SNAPSHOT

COPY debian.sh /tmp/debian.sh

RUN set -eu; \
    export DEBIAN_FRONTEND=noninteractive LC_ALL=C; \
    sh /tmp/debian.sh prepare; \
    apt-get update; \
    apt-get install -y --no-install-recommends gcc libc6-dev; \
    sh /tmp/debian.sh collect c; \
    [ -x /out/usr/bin/gcc ]; \
    mkdir -p /out/usr/local/bin; \
    ln -s /usr/bin/gcc /out/usr/local/bin/cc; \
    du -sm /out | cut -f1 > /out/opt/c/megabytes; \
    chmod 644 /out/opt/c/megabytes

FROM scratch
COPY --from=build /out/ /
