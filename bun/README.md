# bun kit

Bun in `/usr/local/bin` (`bun`, `bunx`), copied from the official `oven/bun:<version>-slim` image, pinned by digest. It is for the tools that call a system Bun, such as Lustre's build with `bun = "system"`, which then downloads none of its own.

That image is Debian 12, and the sandbox's is Debian 13. Bun needs only glibc, which runs programs built for an older one, and nothing is installed from that image: the kit takes the one program.

It opens no host: `bunx`, or `bun install`, fetches a package only if the sandbox's policy or another kit, such as `node`, opens the registry.

## Args

`version` and `digest` (the digest of `oven/bun:<version>-slim`) are set together. The image fails to build when the digest's Bun release is not `version`.
