#!/bin/sh
# Tests the node kit. Run it inside the sandbox that node.sbxenv.yaml declares:
# see README.md.
. "$(dirname "$0")/lib.sh"

# fetch goes through the sandbox's proxy to the host the kit allows.
node_fetches() {
  [ "$(node -e 'fetch("https://registry.npmjs.org/is-number/7.0.0").then((r) => r.json()).then((p) => console.log(p.version))')" = 7.0.0 ]
}

installs_npm_packages() {
  npm ci &&
    [ "$(node main.js)" = '"42" is a number: true, "forty-two": false' ]
}

# npx --no runs the program of a package the project has. It refuses one the
# project doesn't have, though the registry, which the kit allows, has it, and
# installs nothing.
npx_runs_only_the_projects() (
  project_with_a_program &&
    [ "$(without_network npx --no -- kit-greeting)" = "run by the project" ] || return 1
  export npm_config_cache="$PWD/cache"
  ! npx --no -- semver 1.2.3 >refusal 2>&1 || return 1
  cat refusal
  grep -q 'canceled due to missing packages' refusal &&
    ! find cache -name node_modules | grep .
)

check "node, npm, npx and corepack are the kit's" come_from /usr/local/bin node npm npx corepack
check "node is the release the kit's YAML names" is_the_release_asked_for node
check "npx --no runs a project's program, and installs none" npx_runs_only_the_projects
check "corepack runs" corepack --version
check "node fetches from the registry" node_fetches
check "registry.npmjs.org is only read" is_only_read https://registry.npmjs.org/

fresh_project numbers
check "a project installs its packages with npm ci, and runs" installs_npm_packages

exit "$failed"
