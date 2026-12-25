# syntax=docker/dockerfile:1
# ImageMagick 7, webp's tools and Ghostscript's ICC profiles, from Debian's
# packages. The build stage is the sandbox's own image, so that apt works out
# which libraries it lacks. image-tools.yaml has its digest.
ARG IMAGE_DIGEST
FROM docker.io/sbx/claude@${IMAGE_DIGEST} AS build
USER root

# Debian's archive as it was at this time: image-tools.yaml has the value.
ARG SNAPSHOT

COPY debian.sh policy.xml /tmp/

RUN set -eu; \
    export DEBIAN_FRONTEND=noninteractive LC_ALL=C; \
    sh /tmp/debian.sh prepare; \
    apt-get update; \
    apt-get install -y --no-install-recommends imagemagick webp libgs-common; \
    # Where Debian's ImageMagick reads its policy, in place of the package's.
    [ -f /etc/ImageMagick-7/policy.xml ]; \
    install -m 644 /tmp/policy.xml /etc/ImageMagick-7/policy.xml; \
    sh /tmp/debian.sh collect image-tools; \
    du -sm /out | cut -f1 > /out/opt/image-tools/megabytes; \
    chmod 644 /out/opt/image-tools/megabytes

FROM scratch
COPY --from=build /out/ /
