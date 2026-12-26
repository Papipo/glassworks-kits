# syntax=docker/dockerfile:1
# gitleaks from its official release, checked against the checksums kept here, in
# an image that is only this file.
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS build

ARG TARGETARCH
# The release and the sha256 of its two archives: gitleaks.yaml has the values.
ARG GITLEAKS_VERSION
ARG GITLEAKS_SHA256_AMD64
ARG GITLEAKS_SHA256_ARM64

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*

# The program isn't run to confirm its version: the archive's address holds the
# version, and the sum fixes its bytes.
RUN set -eu; \
    case "$TARGETARCH" in \
      amd64) arch=x64; sum="$GITLEAKS_SHA256_AMD64" ;; \
      arm64) arch=arm64; sum="$GITLEAKS_SHA256_ARM64" ;; \
      *) echo "unsupported TARGETARCH: $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    mkdir -p /out/usr/local/bin /tmp/dl; \
    cd /tmp/dl; \
    curl -fsSL -o gitleaks.tar.gz "https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_linux_${arch}.tar.gz"; \
    echo "$sum  gitleaks.tar.gz" | sha256sum -c -; \
    tar -xzOf gitleaks.tar.gz gitleaks > gitleaks; \
    install -m 0755 -o 0 -g 0 gitleaks /out/usr/local/bin/gitleaks

FROM scratch
COPY --from=build /out/ /
