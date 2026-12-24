#!/bin/sh
# Installs Debian's packages in the sandbox's own image, for a kit to ship what
# the image lacks. Every kit that does so has this same file, because sbx builds
# a kit from its own folder.
set -eu
export LC_ALL=C

# Some of Debian's packages ask for another by its exact version, as sqlite3 does
# for libsqlite3-0. The image has rebuilds, whose versions are Debian's with a
# suffix: +dhiN, after a +deb13u0 where Debian's has no +deb13uN. This makes
# dpkg's status say that each provides Debian's version of itself too.
# Not dirmngr: the image's gnupg breaks every dirmngr older than the rebuild, and
# a rebuild that also provides Debian's version counts as one.
provides() {
  awk '
    BEGIN { RS = ""; ORS = "\n\n" }
    $2 != "dirmngr" && match($0, /\nVersion: [^\n]*\+dhi[0-9]+\n/) {
      name = $2
      version = substr($0, RSTART + 10, RLENGTH - 11)
      sub(/\+dhi[0-9]+$/, "", version)
      own = name " (= " version ")"
      if (sub(/\+deb13u0$/, "", version)) own = own ", " name " (= " version ")"
      if (!sub(/\nProvides: /, "&" own ", ")) sub(/\nVersion: [^\n]*/, "&\nProvides: " own)
    }
    { print }
  '
}

# dpkg also lists a removed package that left its configuration files.
installed() {
  dpkg-query -W -f '${db:Status-Status} ${binary:Package} ${Version}\n' | sed -n 's/^installed //p' | sort
}

case "$1" in
  provides) provides ;;
  installed) installed ;;
  *) echo "debian.sh: no such call: $1" >&2; exit 1 ;;
esac
