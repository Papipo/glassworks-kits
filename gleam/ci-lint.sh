#!/bin/sh
# Runs the kit's lint check in the folder PROJECT, with the gleam and tarnish that
# gleam.yaml pins. The workflow gleam-lint runs it: sh ci-lint.sh PROJECT
# It deletes PROJECT's build.
set -eu

fail() {
  printf 'ci-lint.sh: %s\n' "$1" >&2
  exit 1
}

project=${1:?the folder of the project to lint}
[ -f "$project/gleam.toml" ] || fail "there is no gleam.toml in $project"

kit=$(cd -- "$(dirname -- "$0")" && pwd)

cd -- "$project"
# gleam would follow a link in it out of the project.
rm -rf -- build
# gleam writes to these, and would follow a link out of the project.
links=$(find . \( -path ./build -o -path './build/*' -o -path ./manifest.toml \) -type l)
[ -z "$links" ] || fail "build and manifest.toml must be and hold no link: find build manifest.toml -type l finds it"

# arg NAME: the default of that arg in the kit's YAML.
arg() {
  awk -v name="  $1:" '$0 == name { on = 1 } on && /^    default:/ { gsub(/"/, ""); print $2; exit }' "$kit/gleam.yaml"
}

lint=$(awk '
  /^  - name: / { on = $0 == "  - name: lint"; script = 0 }
  on && script && sub(/^        /, "") { print }
  on && /^      - \|$/ { script = 1 }
' "$kit/checks.yaml")
[ -n "$lint" ] || fail "checks.yaml has no script for the check lint"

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

PATH=$PROGRAMS:$PATH sh -c "$lint"
