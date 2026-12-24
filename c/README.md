# c kit

A C compiler and the C library's headers, for packages that hold C compiled when a project is built, such as the SQLite driver of Erlang and Gleam. Nothing else: no `make`, and no other library's headers.

## What the agent gets

- `gcc` in `/usr/bin`, and `cc` in `/usr/local/bin`, which is a link to it.
- The headers of the C library and of Linux, in `/usr/include`.
- `/opt/c/packages`, the packages all of it comes from, with their versions.

Their files are laid over the sandbox's: a library the sandbox already had is replaced by the kit's, possibly an older one, and dpkg there knows nothing of it. The packages are as old as the pins: nothing refreshes them but setting the two args below again.

It adds 203 MB to the image on amd64.

## Where it comes from

Ubuntu's packages `gcc` and `libc6-dev`, and the packages they need that an `ubuntu:26.04` image doesn't have. A sandbox is made of Ubuntu 26.04, so the headers are those of the C library that programs run on there: a compiler copied from another distribution's image would bring another's.

Two things pin them: the digest of the `ubuntu:26.04` image they are worked out in, and the time of the [snapshot](https://snapshot.ubuntu.com) of Ubuntu's archive they are installed from. apt checks each package against the archive's signature. The snapshot is of the time the image was made: the image's build fails if installing from it changes the version of a package the image already had, such as the C library.

## Args

`ubuntuDigest` and `snapshot`, set together. After changing them, `test/run.sh` says the size to write above.
