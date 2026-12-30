#!/bin/sh
# Installs gleam and tarnish in the folder DESTINATION, from their official releases,
# checked against the checksums it is given: sh download.sh DESTINATION
# The image's build and ci-lint.sh run it, with the values of gleam.yaml.
set -eu

destination=${1:?the folder to install in}
: "${TARGETARCH:?}"
# The releases' own checksums come from where their files do, so they prove
# nothing about who put them there.
: "${GLEAM_VERSION:?}" "${GLEAM_SHA256_AMD64:?}" "${GLEAM_SHA256_ARM64:?}"
: "${TARNISH_VERSION:?}" "${TARNISH_SHA256_AMD64:?}" "${TARNISH_SHA256_ARM64:?}"

case $TARGETARCH in
  amd64)
    gleam_arch=x86_64 gleam_sum=$GLEAM_SHA256_AMD64
    tarnish_arch=amd64 tarnish_sum=$TARNISH_SHA256_AMD64
    ;;
  arm64)
    gleam_arch=aarch64 gleam_sum=$GLEAM_SHA256_ARM64
    tarnish_arch=aarch64 tarnish_sum=$TARNISH_SHA256_ARM64
    ;;
  *)
    echo "unsupported TARGETARCH: $TARGETARCH" >&2
    exit 1
    ;;
esac

downloads=$(mktemp -d)
trap 'rm -rf "$downloads"' EXIT

# download URL SHA256 FILE: the file has that checksum, or the script ends.
download() {
  curl -fsSL -o "$3" "$1"
  echo "$2  $3" | sha256sum -c -
}

download "https://github.com/gleam-lang/gleam/releases/download/v$GLEAM_VERSION/gleam-v$GLEAM_VERSION-$gleam_arch-unknown-linux-musl.tar.gz" \
  "$gleam_sum" "$downloads/gleam.tar.gz"
tar -xzf "$downloads/gleam.tar.gz" -C "$downloads" gleam
install -m 0755 "$downloads/gleam" "$destination/gleam"
[ "$("$destination/gleam" --version)" = "gleam $GLEAM_VERSION" ] ||
  { echo "the archive isn't gleam $GLEAM_VERSION" >&2; exit 1; }

# The asset's name holds the OTP it was built with, which a new release may change.
download "https://tangled.org/renatillas.dev/tarnish/tags/v$TARNISH_VERSION/download/tarnish-$tarnish_arch-linux-otp-29.1.1" \
  "$tarnish_sum" "$downloads/tarnish"
install -m 0755 "$downloads/tarnish" "$destination/tarnish"
