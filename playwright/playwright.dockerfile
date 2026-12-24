# syntax=docker/dockerfile:1
# The headless shell of Chromium and the WebKit of one Playwright release,
# fetched by its own installer, and the system libraries they need, from
# Debian's packages.
# playwright.yaml has the args' values.
ARG IMAGE_DIGEST
ARG NODE_VERSION
ARG NODE_DIGEST
FROM node:${NODE_VERSION}-trixie-slim@${NODE_DIGEST} AS installer
ARG PLAYWRIGHT_VERSION
WORKDIR /installer
COPY package.json package-lock.json ./
RUN set -eu; \
    # Only the files package-lock.json has the hashes of.
    npm ci --ignore-scripts --no-fund --no-audit; \
    got="$(node -p 'require("./node_modules/playwright/package.json").version')"; \
    if [ "$got" != "$PLAYWRIGHT_VERSION" ]; then echo "Playwright mismatch: package-lock.json has $got, asked for $PLAYWRIGHT_VERSION" >&2; exit 1; fi

# Nothing checks the browsers' archives, and unpacking one can write through a
# link it brings. So they are unpacked in a stage that only their folder is taken
# from. It is Debian 13, as the sandbox's image is: the installer picks the same
# builds.
FROM installer AS browsers
RUN set -eu; \
    PLAYWRIGHT_BROWSERS_PATH=/ms-playwright ./node_modules/.bin/playwright install --only-shell chromium webkit; \
    # The modes they are shipped with, set here because their folder goes from
    # this stage straight into the last one. The build stage checks that nothing
    # there is setuid or setgid or has capabilities, and that others can't write.
    chmod -R a+rX,go-w /ms-playwright; \
    find /ms-playwright -perm /6000 -exec chmod ug-s {} +

# The sandbox's own image, so that apt works out which libraries it lacks.
FROM docker.io/sbx/claude@${IMAGE_DIGEST} AS build
USER root

# Where Playwright looks for its browsers. The folders above the link keep the
# owner and mode they have in the image, read before the installer runs as root;
# one it lacks is the agent's.
RUN set -eu; \
    mkdir -p /out/home/agent/.cache; \
    for folder in /home /home/agent /home/agent/.cache; do \
      if [ -d "$folder" ]; then \
        chown --reference="$folder" "/out$folder"; \
        chmod --reference="$folder" "/out$folder"; \
      else \
        chown 1000:1000 "/out$folder"; \
        chmod 755 "/out$folder"; \
      fi; \
    done; \
    ln -s /opt/ms-playwright /out/home/agent/.cache/ms-playwright; \
    chown -h 1000:1000 /out/home/agent/.cache/ms-playwright

# Some of Debian's packages ask for another by its exact version, as libncurses6
# does for libtinfo6. The image has rebuilds, whose versions are Debian's with a
# suffix: +dhiN, after a +deb13u0 where Debian's has no +deb13uN. This makes
# dpkg's status say that each provides Debian's version of itself too.
# Not dirmngr: the image's gnupg breaks every dirmngr older than the rebuild, and
# a rebuild that also provides Debian's version counts as one.
COPY <<'EOF' /tmp/provides.awk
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
EOF

# Debian's archive as it was at this time.
ARG SNAPSHOT
ARG PLAYWRIGHT_VERSION

# Mounted, not copied, because the builder's disk is small. Node.js and
# Playwright's installer come from the stage before the browsers'. The browsers
# are here only to be counted and checked: a bind mount is read-only.
RUN --mount=type=bind,from=installer,source=/usr/local,target=/tmp/node \
    --mount=type=bind,from=installer,source=/installer/node_modules,target=/tmp/node_modules \
    --mount=type=bind,from=browsers,source=/ms-playwright,target=/tmp/ms-playwright \
    set -eu; \
    export DEBIAN_FRONTEND=noninteractive LC_ALL=C PATH="/tmp/node/bin:$PATH"; \
    # The snapshot is the only source, checked against Debian's keys: the main
    # archive, and the one that security fixes come out in first. A snapshot's
    # Release file has expired, so apt is told not to check its date.
    rm -f /etc/apt/sources.list.d/*; \
    options="check-valid-until=no signed-by=/usr/share/keyrings/debian-archive-keyring.pgp"; \
    echo "deb [$options] https://snapshot.debian.org/archive/debian/$SNAPSHOT trixie main" > /etc/apt/sources.list; \
    echo "deb [$options] https://snapshot.debian.org/archive/debian-security/$SNAPSHOT trixie-security main" >> /etc/apt/sources.list; \
    # Without the error mode, an index that fails to download is only a warning.
    # In a file, because it is Playwright's installer that runs apt-get.
    echo 'APT::Update::Error-Mode "any";' > /etc/apt/apt.conf.d/99-error-mode; \
    # In place, so that the file keeps its owner and mode.
    awk -f /tmp/provides.awk /var/lib/dpkg/status > /tmp/status; \
    cat /tmp/status > /var/lib/dpkg/status; \
    grep -q '^Provides: gcc-14-base (= ' /var/lib/dpkg/status || { echo "the edit of dpkg's status did nothing: gcc-14-base isn't the rebuild expected" >&2; exit 1; }; \
    # Another package that the edit has to leave out, as dirmngr, shows here.
    apt-get check || { echo "the image's own packages don't hold together once they provide Debian's versions" >&2; exit 1; }; \
    # Installed ones alone: dpkg also lists a removed package that left its
    # configuration files.
    dpkg-query -W -f '${db:Status-Status} ${binary:Package} ${Version}\n' | sed -n 's/^installed //p' | sort > /tmp/image; \
    find /usr /etc ! -type d | sort > /tmp/had; \
    find /usr /etc -type d | sort > /tmp/had-folders; \
    /tmp/node_modules/.bin/playwright install-deps chromium webkit; \
    # The lists its apt-get update left.
    for list in "debian_${SNAPSHOT}_dists_trixie" "debian-security_${SNAPSHOT}_dists_trixie-security"; do \
      ls /var/lib/apt/lists | grep -q "^snapshot\.debian\.org_archive_${list}_main_.*_Packages"; \
    done; \
    # The archives of the packages, now installed.
    apt-get clean; \
    dpkg-query -W -f '${db:Status-Status} ${binary:Package} ${Version}\n' | sed -n 's/^installed //p' | sort > /tmp/after; \
    # One that changed means that what is copied out was built for another
    # version of it than the sandbox has.
    if comm -23 /tmp/image /tmp/after | grep .; then echo "the snapshot changes packages of the image" >&2; exit 1; fi; \
    # Every file the image didn't have, not those dpkg -L lists: no package owns
    # GLib's compiled schemas, without which WebKit's network process aborts.
    [ -f /usr/share/glib-2.0/schemas/gschemas.compiled ]; \
    find /usr /etc ! -type d | sort | comm -13 /tmp/had - \
      | grep -v -E '^/usr/share/(doc|man|info|lintian|bug|locale)/' \
      # What installing leaves behind: this build's id, a lock and the backups of
      # the user and group files.
      | grep -v -E '^/etc/(machine-id|\.pwd\.lock|(passwd|shadow|group|gshadow|subuid|subgid)-)$' > /tmp/added; \
    # Hard links, not copies, for the disk's sake. So the bits and capabilities
    # taken off in /out below are taken off the installed files too, which aren't
    # shipped.
    xargs -d '\n' cp -al --parents -t /out < /tmp/added; \
    # The loader's cache, in place of the image's. Every library loads without
    # it, but Playwright looks for WebKit's in it and refuses to launch.
    ldconfig; \
    cp -a --parents -t /out /etc/ld.so.cache; \
    # Not in the browsers' folder, where an archive could have left a link of
    # that name.
    mkdir -p /out/opt/playwright; \
    echo "$PLAYWRIGHT_VERSION" > /out/opt/playwright/playwright-version.txt; \
    comm -13 /tmp/image /tmp/after > /out/opt/playwright/packages.txt; \
    # For CI's log: what comes beyond the browsers' own libraries.
    cat /out/opt/playwright/packages.txt; \
    sed -n '\|^/etc/|p' /tmp/added; \
    # Of the browsers and /out together: the last line is the total.
    du -cms /tmp/ms-playwright /out | tail -n 1 | cut -f1 > /out/opt/playwright/megabytes; \
    chmod -R a+rX,go-w /out/opt; \
    # The sandbox lacks the users and groups that apt made here, and their numbers
    # may be someone else's there: what isn't root's, or is a folder its group can
    # write, is listed for CI's log before it changes. A folder the image has
    # keeps the image's owner and mode.
    find /out/usr /out/etc -type d | sed 's|^/out||' | sort | comm -13 /tmp/had-folders - | sed 's|^|/out|' > /tmp/added-folders; \
    tr '\n' '\0' < /tmp/added-folders | find -files0-from - -maxdepth 0 \( ! -uid 0 -o ! -gid 0 -o -perm /020 \) -ls; \
    xargs -r -d '\n' chown 0:0 < /tmp/added-folders; \
    xargs -r -d '\n' chmod g-w < /tmp/added-folders; \
    find /out/usr /out/etc ! -type d \( ! -uid 0 -o ! -gid 0 \) -ls; \
    find /out/usr /out/etc ! -type d -exec chown -h 0:0 {} +; \
    find /out/usr /out/etc ! -type d ! -type l -exec chmod g-w {} +; \
    # Such as D-Bus's launch helper, which GTK's packages bring.
    find /out -perm /6000 -exec chmod ug-s {} +; \
    # The browsers are checked with the rest, but nothing is taken off them here.
    if find /out /tmp/ms-playwright -perm /6000 | grep .; then echo "a file of the kit is setuid or setgid" >&2; exit 1; fi; \
    # Installing also gives a program some of root's powers, as GStreamer does. A
    # second name of the same file has none left to take off: the check after the
    # loop decides.
    getcap -r /out > /tmp/capabilities; \
    sed 's/ cap_[^/]*$//' /tmp/capabilities | while IFS= read -r file; do setcap -r "$file" || :; done; \
    getcap -r /out /tmp/ms-playwright > /tmp/capabilities; \
    if grep . /tmp/capabilities; then echo "a file of the kit has capabilities" >&2; exit 1; fi; \
    if find /out /tmp/ms-playwright \( -type f -o -type d \) -perm /002 | grep .; then echo "others can write a file or folder of the kit" >&2; exit 1; fi; \
    # For CI's log: the builder's disk is small.
    df -m /

FROM scratch
# First, because it brings /opt with its owner and mode.
COPY --from=build /out/ /
# Root's, whatever owners an archive left there.
COPY --chown=0:0 --from=browsers /ms-playwright /opt/ms-playwright
