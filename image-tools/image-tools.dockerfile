# syntax=docker/dockerfile:1
# ImageMagick 7, webp's tools and Ghostscript's ICC profiles, from Debian's
# packages. The build stage is the sandbox's own image, so that apt works out
# which libraries it lacks. image-tools.yaml has its digest.
ARG IMAGE_DIGEST
FROM docker.io/sbx/claude@${IMAGE_DIGEST} AS build
USER root

# Debian's archive as it was at this time: image-tools.yaml has the value.
ARG SNAPSHOT

COPY policy.xml /tmp/policy.xml

RUN set -eu; \
    export DEBIAN_FRONTEND=noninteractive LC_ALL=C; \
    # The snapshot is the only source, checked against Debian's keys: the main
    # archive, and the one that security fixes come out in first. A snapshot's
    # Release file has expired, so apt is told not to check its date.
    rm -f /etc/apt/sources.list.d/*; \
    options="check-valid-until=no signed-by=/usr/share/keyrings/debian-archive-keyring.pgp"; \
    echo "deb [$options] https://snapshot.debian.org/archive/debian/$SNAPSHOT trixie main" > /etc/apt/sources.list; \
    echo "deb [$options] https://snapshot.debian.org/archive/debian-security/$SNAPSHOT trixie-security main" >> /etc/apt/sources.list; \
    # Debian's libgomp1 and libatomic1 ask for Debian's exact version of
    # gcc-14-base, a package of documentation only. The image has a rebuild of
    # that version, with a suffix: here it says that it is Debian's too.
    sed -i '/^Package: gcc-14-base$/,/^$/s/^Version: \(.*\)+deb13u[0-9]*+dhi[0-9]*$/&\nProvides: gcc-14-base (= \1)/' /var/lib/dpkg/status; \
    grep -q '^Provides: gcc-14-base (= ' /var/lib/dpkg/status || { echo "gcc-14-base isn't the rebuild expected" >&2; exit 1; }; \
    # Installed ones alone: dpkg also lists a removed package that left its
    # configuration files.
    dpkg-query -W -f '${db:Status-Status} ${binary:Package} ${Version}\n' | sed -n 's/^installed //p' | sort > /tmp/image; \
    find /usr /etc ! -type d | sort > /tmp/had; \
    # Without the error mode, an index that fails to download is only a warning.
    apt-get -o APT::Update::Error-Mode=any update; \
    for list in "debian_${SNAPSHOT}_dists_trixie" "debian-security_${SNAPSHOT}_dists_trixie-security"; do \
      ls /var/lib/apt/lists | grep -q "^snapshot\.debian\.org_archive_${list}_main_.*_Packages"; \
    done; \
    apt-get install -y --no-install-recommends imagemagick webp libgs-common; \
    dpkg-query -W -f '${db:Status-Status} ${binary:Package} ${Version}\n' | sed -n 's/^installed //p' | sort > /tmp/after; \
    # One that changed means that what is copied out was built for another
    # version of it than the sandbox has.
    if comm -23 /tmp/image /tmp/after | grep .; then echo "the snapshot changes packages of the image" >&2; exit 1; fi; \
    # Where Debian's ImageMagick reads its policy, in place of the package's.
    [ -f /etc/ImageMagick-7/policy.xml ]; \
    install -m 644 /tmp/policy.xml /etc/ImageMagick-7/policy.xml; \
    # Every file the image didn't have, not those dpkg -L lists: magick and the
    # IM6 names are alternatives, links that no package owns.
    find /usr /etc ! -type d | sort | comm -13 /tmp/had - \
      | grep -v -E '^/usr/share/(doc|man|info|lintian|bug|locale)/' > /tmp/added; \
    mkdir -p /out/opt/image-tools; \
    xargs -d '\n' cp -a --parents -t /out < /tmp/added; \
    comm -13 /tmp/image /tmp/after > /out/opt/image-tools/packages.txt; \
    du -sm /out | cut -f1 > /out/opt/image-tools/megabytes; \
    chmod 755 /out/opt /out/opt/image-tools; \
    chmod 644 /out/opt/image-tools/*; \
    if find /out -type f -perm /6000 | grep .; then echo "a file of the kit is setuid or setgid" >&2; exit 1; fi; \
    getcap -r /out > /tmp/capabilities; \
    if grep . /tmp/capabilities; then echo "a file of the kit has capabilities" >&2; exit 1; fi; \
    if find /out \( -type f -o -type d \) -perm /002 | grep .; then echo "others can write a file or folder of the kit" >&2; exit 1; fi

FROM scratch
COPY --from=build /out/ /
