# erlang kit

Erlang/OTP and `rebar3` in `/usr/local/bin` (`erl`, `erlc`, `escript`, `epmd`, `rebar3`), copied from the official `erlang:<otpVersion>-slim` image, pinned by digest.

Three skills hold the OTP design principles, loaded when the work calls for them: `otp-supervision-tree`, `otp-workers` and `otp-applications-and-releases`. The network policy allows `erlang.org` and `www.erlang.org`, for the OTP documentation.

## Args

`otpVersion` and `otpDigest` (the digest of `erlang:<otpVersion>-slim`) are set together. The image fails to build when the digest's OTP release is not `otpVersion`.
