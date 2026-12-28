# erlang kit

Erlang/OTP and `rebar3` in `/usr/local/bin` (`erl`, `erlc`, `escript`, `epmd`, `rebar3`), copied from the official `erlang:<otpVersion>-slim` image, pinned by digest.

Three skills hold the OTP design principles, loaded when the work calls for them: `otp-supervision-tree`, `otp-workers` and `otp-applications-and-releases`. The network policy allows `erlang.org` and `www.erlang.org`, for reading only: the OTP documentation is there.

## Packages that hold C

Some packages hold C that rebar3 compiles when the project is built, such as `esqlite`, the SQLite driver under Gleam's `sqlight`. rebar3 compiles it with its plugin `pc`, which it fetches from hex on every clean build. The kit brings the plugin's source, from its tarball on hex and checked against a checksum kept in the kit, in `/opt/erlang/rebar3/checkouts/pc`. The line `{checkouts_dir, "/opt/erlang/rebar3/checkouts"}` in rebar3's global configuration for the agent, `~/.config/rebar3/rebar.config`, makes rebar3 take it from there, so no build asks hex for it.

Every project gets this version of the plugin, whatever version its packages ask for. And that line takes the place of rebar3's default: a project's own `_checkouts` folder is not read in the sandbox, unless its `rebar.config` names it with a `checkouts_dir` line of its own.

The plugin calls `cc`, which the `c` kit brings. Without that kit the build fails with `cc: not found`. The package itself stays the project's, compiled in its `build` folder.

## Args

`otpVersion` and `otpDigest` (the digest of `erlang:<otpVersion>-slim`) are set together. The image fails to build when the digest's OTP release is not `otpVersion`.

`pcVersion` and `pcSha256` (the sha256 of `pc-<pcVersion>.tar` on hex) are set together. A checksum that doesn't match fails the image's build.
