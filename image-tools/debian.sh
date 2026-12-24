#!/bin/sh
# Installs Debian's packages in the sandbox's own image, for a kit to ship what
# the image lacks. Every kit that does so has this same file, because sbx builds
# a kit from its own folder. Its dockerfile runs, as root:
#   SNAPSHOT=TIME sh debian.sh prepare
#   apt-get update, and the install
#   SNAPSHOT=TIME sh debian.sh collect KIT, which leaves what to ship in /out
# A kit that has to change what it ships before it is checked calls copy KIT in
# place of collect KIT, and safe /out itself once it has.
# test/glassworks.sh makes the other calls: provides, installed, unchanged,
# shipped and link.
set -eu
export LC_ALL=C

# Some of Debian's packages ask for another by its exact version, as sqlite3 does
# for libsqlite3-0, and libc6-dev for libc6. The image has rebuilds, whose
# versions are Debian's with a suffix: +dhiN, after a +deb13u0 where Debian's has
# no +deb13uN. This makes dpkg's status say that each provides Debian's version
# of itself too.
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
  dpkg-query -W -f '${db:Status-Status} ${binary:Package} ${Version}\n' | sed -n 's/^installed //p' | sort | grep . ||
    fail "dpkg lists no installed package"
}

# Not the folders: cp --parents makes those a file needs.
files() { find /usr /etc ! -type d | sort; }

fail() { echo "$1" >&2; exit 1; }

# unchanged BEFORE AFTER: every package of the first list is in the second. One
# that isn't means that what is copied out was built for another version of it
# than the sandbox has.
unchanged() {
  changed=$(comm -23 "$1" "$2")
  [ -z "$changed" ] || fail "the snapshot changes packages of the image: $changed"
}

# Of the new files it reads, those to ship: not documentation, nor what installing
# leaves behind, which is this build's id, a lock and the backups of the user and
# group files.
shipped() {
  grep -v -E -e '^/usr/share/(doc|man|info|lintian|bug|locale)/' \
    -e '^/etc/(machine-id|\.pwd\.lock|(passwd|shadow|group|gshadow|subuid|subgid)-)$'
}

# link FOLDER: the files it reads the names of go under it. Links, not copies: a
# second name of a file stays one, whatever xargs splits. So what a kit then
# changes in /out changes in the installed files too, which aren't shipped.
link() { xargs -d '\n' cp -al --parents -t "$1"; }

# safe FOLDER: nothing in it gives a power, or lets others write.
safe() {
  found=$(find "$1" -perm /6000)
  [ -z "$found" ] || fail "a file or folder of the kit is setuid or setgid: $found"
  # By its path: an agent's PATH may lack its folder.
  found=$(/usr/sbin/getcap -r "$1")
  [ -z "$found" ] || fail "a file of the kit has capabilities: $found"
  found=$(find "$1" ! -type l -perm /002)
  [ -z "$found" ] || fail "others can write a file or folder of the kit: $found"
}

prepare() {
  # The snapshot is the only source, checked against Debian's keys: the main
  # archive, and the one that security fixes come out in first. A snapshot's
  # Release file has expired, so apt is told not to check its date.
  rm -f /etc/apt/sources.list.d/*
  options="check-valid-until=no signed-by=/usr/share/keyrings/debian-archive-keyring.pgp"
  echo "deb [$options] https://snapshot.debian.org/archive/debian/$SNAPSHOT trixie main" >/etc/apt/sources.list
  echo "deb [$options] https://snapshot.debian.org/archive/debian-security/$SNAPSHOT trixie-security main" >>/etc/apt/sources.list
  # Without the error mode, an index that fails to download is only a warning.
  echo 'APT::Update::Error-Mode "any";' >/etc/apt/apt.conf.d/99-error-mode

  # In place, so that the file keeps its owner and mode.
  provides </var/lib/dpkg/status >/tmp/status
  cat /tmp/status >/var/lib/dpkg/status
  grep -q '^Provides: gcc-14-base (= ' /var/lib/dpkg/status ||
    fail "the edit of dpkg's status did nothing: gcc-14-base isn't the rebuild expected"
  # Another package that the edit has to leave out, as dirmngr, shows here.
  apt-get check || fail "the image's own packages don't hold together once they provide Debian's versions"

  installed >/tmp/image
  files >/tmp/had
}

copy() {
  for list in "debian_${SNAPSHOT}_dists_trixie" "debian-security_${SNAPSHOT}_dists_trixie-security"; do
    ls /var/lib/apt/lists | grep -q "^snapshot\.debian\.org_archive_${list}_main_.*_Packages" ||
      fail "apt didn't use the snapshot's list: $list"
  done

  installed >/tmp/after
  unchanged /tmp/image /tmp/after

  # Not the files dpkg -L lists: no package owns an alternative's link.
  files | comm -13 /tmp/had - | shipped >/tmp/added
  mkdir -p "/out/opt/$1"
  link /out </tmp/added
  comm -13 /tmp/image /tmp/after >"/out/opt/$1/packages.txt"
  chmod 755 /out/opt "/out/opt/$1"
  chmod 644 "/out/opt/$1/packages.txt"
}

collect() {
  copy "$1"
  safe /out
}

case "$1" in
  prepare | provides | installed | unchanged | shipped | link | safe | copy | collect) "$@" ;;
  *) fail "debian.sh: no such call: $1" ;;
esac
