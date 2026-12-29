#!/bin/sh
# Runs the kit's checks target-attribute and lint in the folder PROJECT, with the
# gleam and tarnish that gleam.yaml pins. The workflow gleam-lint runs it:
# sh ci-lint.sh PROJECT
set -eu

fail() {
  printf 'ci-lint.sh: %s\n' "$1" >&2
  exit 1
}

project=${1:?the folder of the project to lint}
[ -f "$project/gleam.toml" ] || fail "there is no gleam.toml in $project"

kit=$(cd -- "$(dirname -- "$0")" && pwd)

# arg NAME: the default of that arg in the kit's YAML.
arg() {
  awk -v name="  $1:" '$0 == name { on = 1 } on && /^    default:/ { gsub(/"/, ""); print $2; exit }' "$kit/gleam.yaml"
}

# script NAME: the script that checks.yaml has for that check.
script() {
  text=$(awk -v name="  - name: $1" '
    /^  - name: / { on = $0 == name; script = 0 }
    on && script && sub(/^        /, "") { print }
    on && /^      - \|$/ { script = 1 }
  ' "$kit/checks.yaml")
  [ -n "$text" ] || fail "checks.yaml has no script for the check $1"
  printf '%s\n' "$text"
}
target_attribute=$(script target-attribute)
lint=$(script lint)

# PROGRAMS names a folder that has the programs already: a sandbox, where the
# kit's tests run, can't reach what download.sh downloads from.
if [ -z "${PROGRAMS:-}" ]; then
  case $(uname -m) in
    x86_64) arch=amd64 ;;
    aarch64) arch=arm64 ;;
    *) fail "there are no programs for this machine's architecture, $(uname -m)" ;;
  esac
  PROGRAMS=$(mktemp -d)
  trap 'rm -rf "$PROGRAMS"' EXIT
  TARGETARCH=$arch \
    GLEAM_VERSION=$(arg version) \
    GLEAM_SHA256_AMD64=$(arg sha256Amd64) \
    GLEAM_SHA256_ARM64=$(arg sha256Arm64) \
    TARNISH_VERSION=$(arg tarnishVersion) \
    TARNISH_SHA256_AMD64=$(arg tarnishSha256Amd64) \
    TARNISH_SHA256_ARM64=$(arg tarnishSha256Arm64) \
    sh "$kit/download.sh" "$PROGRAMS"
fi

cd -- "$project"
# One run shows the problems of both checks.
status=0
sh -c "$target_attribute" || status=$?
PATH=$PROGRAMS:$PATH sh -c "$lint" || status=$?
exit "$status"
