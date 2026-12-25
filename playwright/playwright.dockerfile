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

COPY debian.sh /tmp/debian.sh

# Debian's archive as it was at this time.
ARG SNAPSHOT
ARG PLAYWRIGHT_VERSION

# Mounted, not copied: this stage ships none of the three. Node.js and
# Playwright's installer come from the stage before the browsers'. The browsers
# are here only to be counted and checked: a bind mount is read-only.
RUN --mount=type=bind,from=installer,source=/usr/local,target=/tmp/node \
    --mount=type=bind,from=installer,source=/installer/node_modules,target=/tmp/node_modules \
    --mount=type=bind,from=browsers,source=/ms-playwright,target=/tmp/ms-playwright \
    set -eu; \
    export DEBIAN_FRONTEND=noninteractive LC_ALL=C PATH="/tmp/node/bin:$PATH"; \
    sh /tmp/debian.sh prepare; \
    find /usr /etc -type d | sort > /tmp/had-folders; \
    /tmp/node_modules/.bin/playwright install-deps chromium webkit; \
    sh /tmp/debian.sh link_added playwright; \
    # No package owns GLib's compiled schemas, without which WebKit's network
    # process aborts.
    [ -f /usr/share/glib-2.0/schemas/gschemas.compiled ]; \
    # The loader's cache, in place of the image's. Every library loads without
    # it, but Playwright looks for WebKit's in it and refuses to launch.
    ldconfig; \
    cp -a --parents -t /out /etc/ld.so.cache; \
    # Not in the browsers' folder, where an archive could have left a link of
    # that name.
    echo "$PLAYWRIGHT_VERSION" > /out/opt/playwright/playwright-version.txt; \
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
    # Installing also gives a program some of root's powers, as GStreamer does. A
    # second name of the same file has none left to take off: the check below
    # decides.
    getcap -r /out > /tmp/capabilities; \
    sed 's/ cap_[^/]*$//' /tmp/capabilities | while IFS= read -r file; do setcap -r "$file" || :; done; \
    sh /tmp/debian.sh safe /out; \
    # Nothing is taken off the browsers here.
    sh /tmp/debian.sh safe /tmp/ms-playwright; \
    # For CI's log: the disk space the build leaves.
    df -m /

FROM scratch
# First, because it brings /opt with its owner and mode.
COPY --from=build /out/ /
# Root's, whatever owners an archive left there.
COPY --chown=0:0 --from=browsers /ms-playwright /opt/ms-playwright
