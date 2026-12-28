# What the test scripts share. Each one sources it, then runs inside a sandbox.
set -u

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0
# Not the kits' folder, where a tool would leave files or find another project's.
cd "$tmp" || exit 1

# check NAME COMMAND...: the command must succeed. Its output shows if it doesn't.
check() {
  name=$1
  shift
  if "$@" >"$tmp/output" 2>&1; then
    echo "ok    $name"
  else
    echo "FAIL  $name"
    cat "$tmp/output"
    failed=1
  fi
}

# fresh_project NAME: a fresh copy of that project of test/, as the current folder.
fresh_project() {
  rm -rf "$tmp/project"
  mkdir "$tmp/project"
  cd "$root/test/$1" || exit 1
  for file in *; do
    [ "$file" = build ] || cp -R "$file" "$tmp/project"
  done
  cd "$tmp/project" || exit 1
}

# without_network COMMAND...: the command reaches no host. Its proxy is a port
# nothing listens at, and so is where rebar3 looks for hex.
without_network() {
  nowhere=http://127.0.0.1:9
  env http_proxy=$nowhere https_proxy=$nowhere HTTP_PROXY=$nowhere HTTPS_PROXY=$nowhere HEX_CDN=$nowhere "$@"
}

# ask URL CURL_ARGUMENT...: puts the answer's status in $status and its body
# in $tmp/body, and prints the status and the start of the body, for some are long.
ask() {
  status=$(curl -sS --max-time 30 -o "$tmp/body" -w '%{http_code}' "$@") || return 1
  echo "$* gave $status"
  head -c 1000 "$tmp/body"
  echo
}

# sbx_refused TEXT...: the last answer is a refusal of sbx's that starts with one of
# these. Its status isn't enough: a CDN may answer a 403 of its own.
sbx_refused() {
  [ "$status" = 403 ] || return 1
  refusal=$(head -n 1 "$tmp/body")
  for text; do
    case $refusal in "$text"*) return 0 ;; esac
  done
  return 1
}

# is_only_read URL: sbx lets a GET of it through, whatever its host answers, and
# refuses a POST, and a GET that names another site in its Host header.
is_only_read() {
  host=${1#https://} && host=${host%%/*}
  by_method="Approval required for $host:443."
  # sbx words it this way for registry-1.docker.io, the one host with paths.
  by_path="Blocked by HTTP policy: http:domain $host:443"
  other_host='Host header does not match CONNECT request'
  ask "$1" && ! sbx_refused "$by_method" "$by_path" && ! sbx_refused "$other_host" &&
    ask "$1" -X POST && sbx_refused "$by_method" "$by_path" &&
    ask "$1" -H 'Host: example.com' && sbx_refused "$other_host"
}

# come_from FOLDER PROGRAM...: the PATH gives each program from that folder.
come_from() {
  folder=$1
  shift
  for program; do
    [ "$(command -v "$program")" = "$folder/$program" ] || { echo "$program: $(command -v "$program")"; return 1; }
  done
}

# arg KIT NAME: the default of that arg in the kit's YAML.
arg() {
  awk -v name="  $2:" '$0 == name { on = 1 } on && /^    default:/ { gsub(/"/, ""); print $2; exit }' "$root/$1/$1.yaml"
}

# is_the_release_asked_for PROGRAM [KIT ARG]: it says it is the version that the
# kit's YAML gives: that of the kit of its name, in version, unless told
# otherwise. Node writes a v before its own, and sqruff its name.
is_the_release_asked_for() {
  got=$("$1" --version) && got=${got##* } && [ "${got#v}" = "$(arg "${2:-$1}" "${3:-version}")" ]
}

# readme_gives_the_size KIT: the kit's README gives the size its image says it
# adds. The figure is amd64's: on another architecture there is nothing to
# compare.
readme_gives_the_size() {
  size=$(cat "/opt/$1/megabytes") || return 1
  echo "the $1 kit adds $size MB"
  [ "$(uname -m)" != x86_64 ] || grep -q "^It adds $size MB to the image on amd64\.$" "$root/$1/README.md"
}

# agent_cannot_write PATH...: each is there, and the agent can write nothing in it.
agent_cannot_write() {
  for path; do
    [ -e "$path" ] || { echo "no $path"; return 1; }
  done
  writable=$(find "$@" -writable) && [ -z "$writable" ] || { echo "$writable"; return 1; }
}

# packages_are_debians KIT PACKAGE...: the kit's list has these, and none that the
# image has installed. The status is asked for because dpkg-query also succeeds
# for a removed package; dhi in a version marks the hardened image's rebuild.
packages_are_debians() {
  list=/opt/$1/packages.txt
  shift
  for package; do
    grep "^$package[: ]" "$list" || return 1
  done
  ! grep dhi "$list" || return 1
  cut -d' ' -f1 "$list" | while read -r package; do
    [ "$(dpkg-query -W -f '${db:Status-Status}' "$package" 2>/dev/null)" != installed ] || { echo "the image has $package"; return 1; }
  done
}

# commands DOCKERFILE: its commands, one a line, without the comments.
commands() {
  awk '/^ *#/ { next } sub(/\\$/, "") { printf "%s", $0; next } { print }' "$1" | tr ';&|' '\n\n\n'
}

# project_with_a_program: a new project, as the current folder, that has a
# package's program, kit-greeting.
project_with_a_program() {
  cd "$(mktemp -d "$tmp/program.XXXXXX")" &&
    mkdir -p node_modules/.bin &&
    echo '{ "name": "program-test", "private": true }' >package.json &&
    printf '%s\n' '#!/bin/sh' 'echo "run by the project"' >node_modules/.bin/kit-greeting &&
    chmod +x node_modules/.bin/kit-greeting
}

# run_check KIT NAME: runs the script that the kit's checks.yaml has for that check
# or action, in the current folder and with no network.
run_check() {
  command=$(awk -v name="  - name: $2" '
    /^  - name: / { on = $0 == name; script = 0 }
    on && script && sub(/^        /, "") { print }
    on && /^      - \|$/ { script = 1 }
  ' "$root/$1/checks.yaml") && [ -n "$command" ] || { echo "no script of $2"; return 1; }
  without_network sh -c "$command"
}

# run_listed_command KIT NAME [TARGETS [TEST]]: runs the command that the kit's
# checks.yaml has as a list, where run_check reads a script, for that check or
# action, or for one named test if NAME is run. TARGETS and TEST fill {targets}
# and {test}. A list on one line can have no item with a comma.
run_listed_command() (
  command=$(awk -v name="$2" '
    function item(text) { gsub(/^"|"$/, "", text); print text }
    /^[a-z]/ { on = 0 }
    /^  - name: / { on = $3 == name }
    name == "run" && /^  run: / { on = 1 }
    on && sub(/^ *(command|run): \[/, "") && sub(/\]$/, "") { count = split($0, items, /, /); for (i = 1; i <= count; i++) item(items[i]) }
    on && sub(/^      - /, "") { item($0) }
  ' "$root/$1/checks.yaml")
  [ -n "$command" ] || { echo "no command: $2"; return 1; }
  targets=${3:-} test=${4:-}
  # Each line is an argument, taken as it is.
  set -f
  IFS='
'
  set -- $command
  for item; do
    shift
    case $item in
      '{targets}') item=$targets ;;
      '{test}') item=$test ;;
    esac
    set -- "$@" "$item"
  done
  "$@"
)

# tests_in_both_browsers: the tests of the project browsers pass, in the current
# folder with its packages installed. A browser that isn't in the kit can't be fetched.
tests_in_both_browsers() {
  run_check playwright e2e >"$tmp/tests" 2>&1 || { cat "$tmp/tests"; return 1; }
  cat "$tmp/tests"
  grep -qF '[chromium]' "$tmp/tests" &&
    grep -qF '[webkit]' "$tmp/tests" &&
    grep -q '^ *2 passed' "$tmp/tests" &&
    [ -s test-results/report.json ]
}

# compares_images: magick writes two PNGs, then reads and compares them. compare
# exits with 1 for images that differ, and with 2 when it can't tell.
compares_images() (
  mkdir "$tmp/compare" && cd "$tmp/compare" &&
    magick -size 8x8 xc:red red.png &&
    magick -size 8x8 xc:blue blue.png &&
    magick compare -metric AE red.png red.png null: || return 1
  magick compare -metric AE red.png blue.png null:
  [ $? -eq 1 ]
)

# refuses_urls: it is magick that refuses them, not the sandbox's network. On
# Linux http and ftp have no decoder, so magick may give that as the reason.
refuses_urls() {
  for scheme in https http ftp; do
    ! magick "$scheme://example.com/a.png" "$tmp/url.png" 2>"$tmp/refusal" || return 1
    cat "$tmp/refusal"
    case "$scheme" in
      https) grep -q 'not allowed by the security policy' "$tmp/refusal" ;;
      *) grep -qE 'not allowed by the security policy|no decode delegate' "$tmp/refusal" ;;
    esac || return 1
  done
}

# plain_text FILE...: printable ASCII, tabs and newlines only. Another byte,
# such as a carriage return or a Unicode line break, may split a line for Claude
# where the checks here see one, or hide text from whoever reviews it.
plain_text() {
  for file; do
    [ "$(LC_ALL=C tr -d '\011\012\040-\176' <"$file" | wc -c)" = 0 ] || { echo "$file"; return 1; }
  done
}

# copy_kits FOLDER: that folder becomes a copy of the kits, test/ and .github/.
copy_kits() {
  rm -rf "$1" && mkdir "$1" && cp -R "$root"/*/ "$root/.github" "$1/"
}

# refused CHECK CHANGE: CHECK passes on a copy of the kits and fails
# once the shell command CHANGE alters it, so a check weakened by mistake shows,
# and one that can't run doesn't count as refusing.
refused() {
  copy_kits "$tmp/copy" || return 1
  (root="$tmp/copy" && "$1") >/dev/null 2>&1 || return 1
  (cd "$tmp/copy" && sh -c "$2") || return 1
  ! (root="$tmp/copy" && "$1") >/dev/null 2>&1
}

# Each skill of the kit the script is named after is where Claude looks for it.
for skill in "$root/$(basename "$0" .sh)"/skills/*/; do
  [ -d "$skill" ] || continue
  name=$(basename "$skill")
  check "skill $name" diff -r "$skill" "$HOME/.claude/skills/$name/"
done
