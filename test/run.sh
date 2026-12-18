#!/bin/sh
# Tests both kits. Run it inside a sandbox made from them: see README.md.
set -u

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0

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

# A fresh copy of the small project, as the current folder.
fresh_project() {
  rm -rf "$tmp/project"
  mkdir "$tmp/project"
  cd "$root/test/project" || exit 1
  cp -R gleam.toml manifest.toml src test "$tmp/project"
  cd "$tmp/project" || exit 1
}

# covers STATUS: gleam-cover exits with it, and writes it with the right lines.
covers() {
  gleam-cover "$tmp/cover.json"
  [ $? -eq "$1" ] || return 1
  printf '{"exit":%s,"modules":[{"file":"src/project.gleam","lines_executed":[2,4],"lines_with_code":[2,3,4]}]}\n' "$1" >"$tmp/expected"
  # Read through echo: whether the document ends in a newline doesn't matter.
  echo "$(cat "$tmp/cover.json")" | diff "$tmp/expected" -
}

# gleam-cover fails, and leaves no document from an earlier run.
covers_nothing() {
  echo old >"$tmp/cover.json"
  ! gleam-cover "$tmp/cover.json" && [ ! -e "$tmp/cover.json" ]
}

# cc compiles a program that uses the C library's headers, and the program runs.
compiles_c() {
  mkdir -p "$tmp/c" &&
    printf '%s\n' '#include <stdio.h>' 'int main(void) { puts("made by cc"); return 0; }' >"$tmp/c/hello.c" &&
    cc -o "$tmp/c/hello" "$tmp/c/hello.c" &&
    [ "$("$tmp/c/hello")" = "made by cc" ]
}

rule_is_the_standards() {
  {
    printf '%s\n' '---' 'paths: ["**/*.gleam", "**/gleam.toml"]' '---'
    cat "$root/gleam/CODING_STANDARDS.md"
  } | diff - "$HOME/.claude/rules/gleam.md"
}

# A kit allows hosts by name, and asks sbx for these four kinds of thing. This
# catches a slip: a pull request can change this script too, so a kit's YAML is
# still read in review.
kits_ask_for_no_more() {
  ! awk '
    function no() { print FILENAME ": " $0 }
    /[*!]|\\[xuU]/ { no() }
    /type:/ { hosts = 0; if ($0 !~ /^  - type: com\.docker\.sandbox\/(network-policy@1|agent-skills@1|agent-skill@1|agent-context@2)$/) no(); next }
    /allow/ { hosts = 1; if ($0 !~ /^ *allow:$/) no(); next }
    hosts && /^ *-/ { if ($0 !~ /^ *- [a-z0-9.-]+$/) no(); next }
    { hosts = 0 }
  ' "$root"/*/*.yaml | grep .
}

fresh_project
check "gleam test passes" gleam test
check "rebar3 runs" rebar3 --version
check "cc compiles a C program, which runs" compiles_c
check "gleam-cover, tests pass" covers 0

fresh_project
sed -i 's/== "positive"/== "negative"/' test/project_test.gleam
check "gleam-cover, a test fails" covers 1

fresh_project
echo 'broken(' >>src/project.gleam
check "gleam-cover, the code doesn't compile" covers_nothing

check "the standards are a rule for Gleam files" rule_is_the_standards
check "the kits allow hosts by name and ask sbx for no more" kits_ask_for_no_more
for skill in "$root"/*/skills/*/; do
  name=$(basename "$skill")
  check "skill $name" diff -r "$skill" "$HOME/.claude/skills/$name/"
done

exit "$failed"
