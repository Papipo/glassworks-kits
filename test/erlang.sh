#!/bin/sh
# Tests the erlang kit. Run it inside the sandbox that erlang.sbxenv.yaml
# declares: see README.md.
. "$(dirname "$0")/lib.sh"

check "rebar3 runs" rebar3 --version
check "erlang.org is only read" is_only_read https://erlang.org/
check "www.erlang.org is only read" is_only_read https://www.erlang.org/

exit "$failed"
