# image-tools kit

ImageMagick 7, webp's tools and Ghostscript's ICC profiles, for taking screenshots apart and making mockups.

## What the agent gets

- `magick` in `/usr/bin`, which reads and writes PSD, and the IM6 names: `convert`, `identify`, `montage`, `compare`, `composite` and `mogrify`.
- `cwebp`, `dwebp`, `gif2webp`, `img2webp`, `webpinfo` and `webpmux`, in `/usr/bin`.
- Ghostscript's ICC profiles, in `/usr/share/color/icc/ghostscript`. Not Ghostscript: PDF, PS and EPS can't be read.
- `/opt/image-tools/packages.txt`, the packages all of it comes from, with their versions. dpkg in the sandbox knows nothing of them.

[`policy.xml`](policy.xml) is ImageMagick's policy: Debian's, with FTP added to the URLs it refuses. An input given as a URL is refused, and a caption can't read a file with `@`. At most 256 MP and 1 GiB of an image's pixels are kept in memory, the rest on disk, more slowly; an image past 32000 pixels a side or 2 GiB of disk is refused. The policy holds for what `magick` is given, not against the agent: a policy in `~/.config/ImageMagick` can loosen it.

It adds 231 MB to the image on amd64.

It opens no host.

## Where it comes from

Debian's packages `imagemagick`, `webp` and `libgs-common`, and those they need that the sandbox's image doesn't have. They are installed in that image, from a [snapshot](https://snapshot.debian.org) of Debian's main archive and of its security archive, both at the same time, and apt checks each against the archives' signatures. The kit has only files the image lacks, so it replaces none of the image's, and the build fails if installing changes the version of a package the image has.

While the kit is built, dpkg's status is edited to say that each of the image's rebuilds of Debian's packages, except `dirmngr`, also provides Debian's version of itself: `libgomp1` and `libatomic1` ask for Debian's exact version of `gcc-14-base`.

Debian's security fixes come out in the security archive first: one published after the snapshot gets here when `snapshot` is set again. If one needs a newer version of a package the image has, the build fails and says so.

## Args

- `imageDigest`: the digest of `docker.io/sbx/claude:2.1.358`, the image a sandbox is made of. It is set again when sbx moves to another, together with the `python-ml`, `playwright`, `sql` and `c` kits'.
- `snapshot`: the time of the snapshot, set together with the `playwright`, `sql` and `c` kits'.

After changing either, `test/image-tools.sh` says the size to write above.
