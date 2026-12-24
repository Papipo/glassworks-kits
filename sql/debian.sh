#!/bin/sh
# Installs Debian's packages in the sandbox's own image, for a kit to ship what
# the image lacks. Every kit that does so has this same file, because sbx builds
# a kit from its own folder.
set -eu
export LC_ALL=C

provides() { cat; }

case "$1" in
  provides) provides ;;
  *) echo "debian.sh: no such call: $1" >&2; exit 1 ;;
esac
