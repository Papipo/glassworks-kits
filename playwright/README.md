# playwright kit

Chromium's headless shell and the WebKit of one Playwright release, for a project's browser tests. Both run headless.

The full Chromium isn't here, so two things don't work: a headed run of Chromium (`--headed`, or `headless: false`), and a project that sets `channel: 'chromium'`, which asks for the full one even headless.

## What the agent gets

- The browsers, in `/opt/ms-playwright`. `~/.cache/ms-playwright`, where Playwright looks, is a link to it.
- `/opt/playwright/playwright-version.txt`, the Playwright release they are of. Another release looks for other builds, so the project's `playwright` package must be of this one.
- The system libraries the browsers need and the image lacks. `/opt/playwright/packages.txt` lists their packages, with their versions. dpkg in the sandbox knows nothing of them.
- What Playwright's installer brings beyond those: ffmpeg, Xvfb and fonts. GTK, which WebKit needs, asks for D-Bus and systemd packages, and those the image lacks come too: they are in `packages.txt` with the rest.

Setuid and setgid bits and file capabilities are taken off what the kit ships, so a program that needs one, such as D-Bus's launch helper, doesn't work as installed. Every file it ships under `/usr` and `/etc`, and every folder it adds there, is root's, and its group can't write it: the users and groups that Debian's packages make aren't in the sandbox.

Playwright for Node.js needs the `node` kit beside this one. The kit doesn't require it, because Playwright for Python drives the same browsers.

It adds 1308 MB to the image on amd64.

It opens no host.

Playwright starts Chromium without Chromium's own sandbox unless a project sets `chromiumSandbox: true`, so a hostile page that breaks out of the renderer runs as the agent.

## Beside another kit that brings libraries

The kit replaces one file of the image's, `/etc/ld.so.cache`, the list of libraries the loader keeps: Playwright looks for WebKit's there before it launches it. The list has the image's libraries and this kit's, not another kit's, such as `image-tools`'. Those still load, because the loader looks in `/usr/lib` and its like for what the list lacks, though not in `/usr/local/lib`. A kit that ships an `/etc/ld.so.cache` of its own can't be used with this one: only one of the two files stays.

## Where it comes from

The browsers are downloaded by Playwright's own installer when the kit is built, from Playwright's hosts: the release names the builds. Nothing checks these downloads but TLS and that installer, so they are unpacked in a build stage of their own, which only their folder is taken from. The installer itself comes from npm's registry, held to the hashes in `package-lock.json`.

The libraries are Debian's packages, those that the installer asks apt for and those they need. They are installed in the sandbox's image, from a [snapshot](https://snapshot.debian.org) of Debian's main archive and of its security archive, both at the same time, and apt checks each against the archives' signatures. The build fails if that changes the version of a package the image has. Many of the image's packages are rebuilds of Debian's, with a suffix on the version, and some of the libraries ask for Debian's exact version of one. So while the kit is built, dpkg's status is edited to say that each rebuild also provides Debian's version of itself, except `dirmngr`, which the image's `gnupg` would then conflict with.

Debian's security fixes come out in the security archive first: one published after the snapshot gets here when `snapshot` is set again. If one needs a newer version of a package the image has, the build fails and says so.

## Args

- `version`: the Playwright release, set together with `package.json` and `package-lock.json`, which the build takes its installer from. To make both again, in this folder: `npm install --package-lock-only --save-exact playwright@VERSION`.
- `imageDigest`: the digest of `docker.io/sbx/claude:2.1.358`, the image a sandbox is made of. It is set again when sbx moves to another, together with the `image-tools`, `python-ml`, `sql` and `c` kits'. On another image, the kit's files can replace newer ones the image has, a security fix among them, and dpkg there still reports the image's version: take a kit made for that image.
- `snapshot`: the time of the snapshot, set together with the `image-tools` kit's, which brings some of the same packages, and the `sql` and `c` kits'.
- `nodeVersion` and `nodeDigest`: the `node` kit's `version` and `digest`, set together with them. This Node.js runs the installer when the kit is built, and isn't shipped.

After changing any of them, `test/playwright.sh` says the size to write above.

## checks.yaml

What the checks of a project with browser tests are: data that nothing reads yet, and that isn't in the image.
