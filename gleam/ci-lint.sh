#!/bin/sh
# Runs the kit's lint check in the folder PROJECT, with the gleam and tarnish that
# gleam.yaml pins. The workflow gleam-lint runs it: sh ci-lint.sh PROJECT
set -eu

fail() {
  printf 'ci-lint.sh: %s\n' "$1" >&2
  exit 1
}

project=${1:?the folder of the project to lint}
[ -f "$project/gleam.toml" ] || fail "there is no gleam.toml in $project"
