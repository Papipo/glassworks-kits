# c kit

A C compiler and the C library's headers, for packages that hold C compiled when a project is built, such as the SQLite driver of Erlang and Gleam. No other library's headers, and no `make`: the sandbox's image has one.

## What the agent gets

- `gcc` in `/usr/bin`, and `cc` in `/usr/local/bin`, which is a link to it.
- The headers of the C library and of Linux, in `/usr/include`.
- `/opt/c/packages.txt`, the packages all of it comes from, with their versions. dpkg in the sandbox knows nothing of them.

It adds SIZE MB to the image on amd64.

## Where it comes from

Debian's packages `gcc` and `libc6-dev`, and those they need that the sandbox's image doesn't have. That image is Debian 13, and they are installed in it when the kit is built, so the headers are those of the C library that programs run on there. The kit replaces nothing of the image's, and the build fails if installing changes the version of a package the image has, as a security fix that needs a newer one would.

While the kit is built, dpkg's status is edited to say that each of the image's rebuilds of Debian's packages, except `dirmngr`, also provides Debian's version of itself: `libc6-dev` asks for Debian's exact version of the C library.

## Args

- `imageDigest`: the digest of `docker.io/sbx/claude:2.1.358`, the image a sandbox is made of. It is set again when sbx moves to another, together with the `image-tools`, `python-ml`, `playwright` and `sql` kits'. On another image, the kit's files can replace newer ones the image has, and dpkg there still reports the image's version: take a kit made for that image.
- `snapshot`: the time of the [snapshot](https://snapshot.debian.org) of Debian's main and security archives that the packages come from, set together with the `image-tools`, `playwright` and `sql` kits'. Nothing else refreshes them.

After changing either, `test/c.sh` says the size to write above.
