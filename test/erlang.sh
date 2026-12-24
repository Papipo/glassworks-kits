#!/bin/sh
# Tests the erlang kit. Run it inside the sandbox that erlang.sbxenv.yaml
# declares: see README.md.
. "$(dirname "$0")/lib.sh"

check "rebar3 runs" rebar3 --version

exit "$failed"
