#!/bin/sh
# Tests the bun kit. Run it inside the sandbox that bun.sbxenv.yaml declares:
# see README.md.
. "$(dirname "$0")/lib.sh"

# A client's entry and the module it imports become one file, as
# Lustre's build asks of a system Bun.
bundles_a_client() (
  mkdir "$tmp/client" && cd "$tmp/client" &&
    echo 'export const greet = (name) => `hello, ${name}`;' >greet.js &&
    printf '%s\n' 'import { greet } from "./greet.js";' 'console.log(greet("bundle"));' >main.js &&
    bun build main.js --minify --outfile out.js &&
    rm greet.js &&
    [ "$(bun out.js)" = "hello, bundle" ]
)

# bunx runs the program of a package the project has, and fetches nothing.
bunx_runs_a_program() (
  project_with_a_program &&
    [ "$(without_network bunx kit-greeting)" = "run by the project" ]
)

check "bun and bunx are the kit's" come_from /usr/local/bin bun bunx
check "bun is the release the kit's YAML names" is_the_release_asked_for bun
check "bun bundles a client into one file" bundles_a_client
check "bunx runs a project's program" bunx_runs_a_program

exit "$failed"
