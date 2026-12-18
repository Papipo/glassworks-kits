#!/bin/sh
# Tests what the erlang and gleam kits do with no c kit beside them. Run it
# inside the sandbox that without-c.sbxenv.yaml declares: see README.md.
. "$(dirname "$0")/lib.sh"

# The build gets as far as compiling the driver's C, and says what is missing.
has_no_compiler() {
  gleam deps download || return 1
  if without_network gleam build >"$tmp/build" 2>&1; then
    cat "$tmp/build"
    return 1
  fi
  cat "$tmp/build"
  grep -q 'cc: not found' "$tmp/build"
}

fresh_project lookup
check "without the c kit, a project that depends on sqlight fails to build for lack of a compiler" has_no_compiler

exit "$failed"
