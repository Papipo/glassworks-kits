#!/bin/sh
# Tests the gleam kit. Run it inside the sandbox that gleam.sbxenv.yaml
# declares: see README.md.
. "$(dirname "$0")/lib.sh"

# covers STATUS ARGUMENT...: gleam-cover, given the arguments, exits with STATUS
# and writes it with the right lines.
covers() {
  status=$1
  shift
  gleam-cover "$tmp/cover.json" "$@"
  [ $? -eq "$status" ] || return 1
  printf '{"exit":%s,"modules":[{"file":"src/project.gleam","lines_executed":[2,4],"lines_with_code":[2,3,4]}]}\n' "$status" >"$tmp/expected"
  # Read through echo: whether the document ends in a newline doesn't matter.
  echo "$(cat "$tmp/cover.json")" | diff "$tmp/expected" -
}

# Of three tests only the two chosen run, and unitest's own report of the same
# run is written too, at a path with a space.
covers_the_chosen_tests() {
  covers 0 --test project_test.positive_test --test project_test.zero_test --json-report "$tmp/the report.json" &&
    grep -q positive_test "$tmp/the report.json" &&
    grep -q zero_test "$tmp/the report.json" &&
    ! grep -q negative_test "$tmp/the report.json"
}

# gleam-cover fails, and leaves no document from an earlier run.
covers_nothing() {
  echo old >"$tmp/cover.json"
  ! gleam-cover "$tmp/cover.json" && [ ! -e "$tmp/cover.json" ]
}

# fails_saying TEXT COMMAND...: the command fails, and prints TEXT.
fails_saying() {
  text=$1
  shift
  "$@" >"$tmp/said" 2>&1
  status=$?
  cat "$tmp/said"
  [ "$status" -ne 0 ] && grep -qF "$text" "$tmp/said"
}

# The build gets as far as compiling the driver's C, and says what is missing.
has_no_compiler() {
  gleam deps download && fails_saying 'cc: not found' without_network gleam build
}

# Rules and skills refer to a rule of the Gleam standards by its number alone.
gleam_rules_have_unique_numbers() {
  numbers=$(grep -o '^[0-9]*\. ' "$root/gleam/CODING_STANDARDS.md") &&
    ! echo "$numbers" | sort | uniq -d | grep .
}

rule_is_the_standards() {
  {
    printf '%s\n' '---' 'paths: ["**/*.gleam", "**/gleam.toml"]' '---'
    cat "$root/gleam/CODING_STANDARDS.md"
  } | diff - "$HOME/.claude/rules/gleam.md"
}

# gleam_refuses TEXT NAME [TEST]: the gleam kit's command of that name fails, and
# prints TEXT.
gleam_refuses() {
  fails_saying "$1" run_listed_command gleam "$2" erlang "${3:-}"
}

# gleam_runs_on_erlang NAME [TEST]: the gleam kit's command of that name passes in a
# project whose own target is JavaScript, so only its --target can have chosen Erlang.
gleam_runs_on_erlang() {
  sed -i '1i target = "javascript"' gleam.toml
  run_listed_command gleam "$1" erlang "${2:-}" || return 1
  [ -d build/dev/erlang ] && [ ! -e build/dev/javascript ] || { echo "not built for Erlang alone:"; ls build/dev; return 1; }
}

builds_without_warnings() {
  gleam_runs_on_erlang build || return 1
  printf '\npub fn warned() {\n  let unused = 1\n  2\n}\n' >>src/project.gleam
  gleam_refuses 'Unused variable' build
}

tests_the_project() {
  gleam_runs_on_erlang test || return 1
  sed -i 's/== "positive"/== "negative"/' test/project_test.gleam
  gleam_refuses positive_test test
}

asks_for_unitest() {
  run_listed_command gleam unitest || return 1
  sed -i '/^unitest/d' gleam.toml
  gleam_refuses 'no unitest' unitest || return 1
  rm -r test
  run_listed_command gleam unitest
}

formats_a_file() {
  echo 'pub fn  badly( ) { 1 }' >src/badly.gleam
  ! gleam format --check || return 1
  run_listed_command gleam format && gleam format --check
}

# Of two tests one fails, so the exit status tells which of them ran.
runs_the_named_test() {
  printf '\npub fn failing_test() {\n  assert project.sign(1) == "negative"\n}\n' >>test/project_test.gleam
  gleam_runs_on_erlang run project_test.positive_test || return 1
  gleam_refuses failing_test run project_test.failing_test
}

# project_to_lint: a new project with no dependencies, as the current folder.
project_to_lint() {
  cd "$(mktemp -d "$tmp/linted.XXXXXX")" &&
    mkdir src &&
    printf '%s\n' 'name = "linted"' 'version = "1.0.0"' >gleam.toml &&
    printf '%s\n' 'pub fn main() -> Nil {' '  Nil' '}' >src/linted.gleam
}

# add_unannotated_function: adds one to the project of project_to_lint.
add_unannotated_function() {
  printf '%s\n' '' 'pub fn add(a, b) {' '  a + b' '}' >>src/linted.gleam
}

# require_annotations: turns the rule missing-annotation on in the current project.
require_annotations() {
  printf '%s\n' '' '[tools.tarnish.rules]' 'missing-annotation = true' >>gleam.toml
}

# append_default_rules: adds the kit's default rules to the current project's.
append_default_rules() {
  cat "$root/gleam/tarnish-rules.toml" >>gleam.toml
}

# lint_finds RULE [COMMAND...]: the command, by default the kit's lint in the current
# folder, fails and reports a problem of that rule. tarnish also names rules that
# found nothing, but not in brackets.
lint_finds() {
  rule=$1
  shift
  [ $# -gt 0 ] || set -- run_check gleam lint
  "$@" >"$tmp/lint" 2>&1
  status=$?
  cat "$tmp/lint"
  # tarnish exits with 2 when it couldn't check the code.
  [ "$status" -eq 1 ] && grep -qF "[$rule]" "$tmp/lint"
}

# The project passes before it has the rule, so the kit turns on none of its own.
lints_by_the_projects_rules() (
  project_to_lint && run_check gleam lint || return 1
  add_unannotated_function
  run_check gleam lint || return 1
  require_annotations
  lint_finds missing-annotation
)

lints_by_the_kits_defaults() (
  project_to_lint && append_default_rules && run_check gleam lint || return 1
  add_unannotated_function
  lint_finds missing-annotation || return 1
  echo 'missing-annotation = false' >>gleam.toml
  lint_finds unused-public && ! grep -F '[missing-annotation]' "$tmp/lint"
)

lints_by_the_defaults_after_an_unended_line() (
  project_to_lint &&
    printf '%s\n%s' '[tools.other]' '# no newline after this' >>gleam.toml &&
    append_default_rules || return 1
  add_unannotated_function
  lint_finds missing-annotation
)

# The lint has no network, so the packages are downloaded before it.
finds_a_logged_secret_by_the_defaults() (
  project_to_lint &&
    printf '%s\n' '' '[dependencies]' 'envoy = ">= 1.0.0 and < 2.0.0"' 'gleam_stdlib = ">= 1.0.0 and < 2.0.0"' >>gleam.toml &&
    append_default_rules || return 1
  printf '%s\n' 'import envoy' 'import gleam/io' '' 'pub fn show_key() -> Nil {' \
    '  case envoy.get("API_KEY") {' '    Ok(key) -> io.println(key)' '    Error(_) -> Nil' '  }' '}' >src/session.gleam
  gleam deps download && lint_finds secret-in-logs
)

# constant-stack stays commented out: its example names a function that the project
# doesn't have, which tarnish reports.
lints_by_the_abbreviation_example() (
  project_to_lint && append_default_rules &&
    sed -i 's/^# \(abbreviation = {\)/\1/' gleam.toml &&
    run_check gleam lint || return 1
  printf '%s\n' '' 'pub fn next(cnt: Int) -> Int {' '  cnt + 1' '}' >>src/linted.gleam
  lint_finds abbreviation
)

refuses_to_lint_when_a_package_cant_be_downloaded() (
  project_to_lint &&
    printf '%s\n' '' '[dependencies]' 'gleam_json = ">= 3.0.0 and < 4.0.0"' >>gleam.toml &&
    fails_saying 'An error occurred while choosing the version of gleam_json' run_check gleam lint
)

# GitHub reads a problem from a line that starts with ::warning or ::error. Elsewhere
# the line would only repeat the problem.
shows_problems_next_to_the_code_on_github() (
  project_to_lint || return 1
  add_unannotated_function
  require_annotations
  unset GITHUB_ACTIONS
  fails_saying missing-annotation run_check gleam lint && ! grep '^::' "$tmp/said" || return 1
  export GITHUB_ACTIONS=true
  fails_saying missing-annotation run_check gleam lint &&
    grep -qE '^::(warning|error) file=src/linted\.gleam,line=5,' "$tmp/said"
)

# ci_lint PROJECT: what the lint workflow runs, with the programs of this sandbox.
ci_lint() {
  PROGRAMS=/usr/local/bin without_network sh "$root/gleam/ci-lint.sh" "$1"
}

# ci_lint_with_no_programs PROJECT: the same, where ci-lint.sh has to download them and can't.
ci_lint_with_no_programs() {
  PROGRAMS='' without_network sh "$root/gleam/ci-lint.sh" "$1"
}

lint_workflow_refuses_a_folder_with_no_project() (
  mkdir "$tmp/no project" && cd "$tmp" &&
    fails_saying 'no gleam.toml in no project' ci_lint 'no project'
)

# lint_workflow_refuses_a_linked_manifest [COMMAND]: manifest.toml is a link to a file
# that isn't there yet, in a folder outside the project. The command, by default
# ci_lint, refuses the project, and nothing is written in that folder.
lint_workflow_refuses_a_linked_manifest() (
  project_to_lint && outside=$(mktemp -d "$tmp/outside.XXXXXX") &&
    ln -s "$outside/manifest.toml" manifest.toml || return 1
  fails_saying 'manifest.toml must not be a link: gleam would write where it leads' "${1:-ci_lint}" .
  refused=$?
  written=$(ls -A "$outside")
  [ -z "$written" ] || { echo "written outside the project: $written"; return 1; }
  return "$refused"
)

# lint_workflow_discards_a_link_at PATH [FILE]: PATH is a link to a folder outside the
# project, or to a FILE that isn't in it yet. The lint passes, and that folder keeps
# the one file it had and gets no other.
lint_workflow_discards_a_link_at() (
  project_to_lint && outside=$(mktemp -d "$tmp/outside.XXXXXX") && touch "$outside/kept" &&
    mkdir -p "$(dirname "$1")" && ln -s "$outside/${2:-}" "$1" || return 1
  ci_lint .
  linted=$?
  found=$(ls -A "$outside")
  [ "$found" = kept ] || { echo "the folder outside the project should hold only kept: $found"; return 1; }
  return "$linted"
)

lint_workflow_refuses_an_unknown_architecture() (
  project_to_lint && machine=$(mktemp -d "$tmp/machine.XXXXXX") &&
    printf '%s\n' '#!/bin/sh' 'echo riscv64' >"$machine/uname" &&
    chmod +x "$machine/uname" || return 1
  PATH=$machine:$PATH
  fails_saying "there are no programs for this machine's architecture, riscv64" ci_lint_with_no_programs .
)

# It is called from another folder, by a path with a space.
lints_for_the_workflow() (
  project_to_lint && mkdir "$tmp/for ci" && cp -R . "$tmp/for ci/project" && cd "$tmp" || return 1
  ci_lint 'for ci/project' || return 1
  (cd 'for ci/project' && add_unannotated_function && require_annotations) || return 1
  lint_finds missing-annotation ci_lint 'for ci/project'
)

# download_with [NAME=VALUE]...: download.sh, with these over values that suit it,
# installs in a new folder, $destination, a gleam that says it is 1.0.0. The same
# archive serves as tarnish, which download.sh never runs.
download_with() {
  destination=$(mktemp -d "$tmp/destination.XXXXXX") && served=$(mktemp -d "$tmp/served.XXXXXX") &&
    printf '%s\n' '#!/bin/sh' 'echo "gleam 1.0.0"' >"$served/gleam" &&
    chmod +x "$served/gleam" &&
    tar -czf "$served/gleam.tar.gz" -C "$served" gleam &&
    mkdir "$served/bin" || return 1
  # It depends on the order of download.sh's arguments: curl -fsSL -o FILE URL.
  printf '%s\n' '#!/bin/sh' "cp '$served/gleam.tar.gz' \"\$3\"" >"$served/bin/curl" &&
    chmod +x "$served/bin/curl" || return 1
  sum=$(sha256sum "$served/gleam.tar.gz") && sum=${sum%% *} || return 1
  env PATH="$served/bin:$PATH" TARGETARCH=amd64 \
    GLEAM_VERSION=1.0.0 GLEAM_SHA256_AMD64="$sum" GLEAM_SHA256_ARM64="$sum" \
    TARNISH_VERSION=1.0.0 TARNISH_SHA256_AMD64="$sum" TARNISH_SHA256_ARM64="$sum" \
    "$@" sh "$root/gleam/download.sh" "$destination"
}

refuses_an_archive_with_another_checksum() {
  download_with || return 1
  zeros=$(printf '%064d' 0)
  fails_saying 'gleam.tar.gz: FAILED' download_with GLEAM_SHA256_AMD64="$zeros" && [ ! -e "$destination/gleam" ] &&
    fails_saying 'tarnish: FAILED' download_with TARNISH_SHA256_AMD64="$zeros" && [ ! -e "$destination/tarnish" ]
}

names_the_variable_that_is_missing() {
  for variable in TARGETARCH GLEAM_VERSION GLEAM_SHA256_AMD64 GLEAM_SHA256_ARM64 \
    TARNISH_VERSION TARNISH_SHA256_AMD64 TARNISH_SHA256_ARM64; do
    fails_saying "$variable: parameter" download_with "$variable=" || { echo "$variable can be missing"; return 1; }
  done
}

lint_workflow_refuses_checks_with_no_lint() (
  project_to_lint && copy_kits "$tmp/copy" || return 1
  root=$tmp/copy
  sed -i 's/^  - name: lint$/  - name: renamed/' "$root/gleam/checks.yaml" &&
    fails_saying 'checks.yaml has no script for the check lint' ci_lint .
)

fresh_project project
check "gleam test passes" gleam test
check "gleam-cover, tests pass" covers 0

fresh_project project
sed -i 's/== "positive"/== "negative"/' test/project_test.gleam
check "gleam-cover, a test fails" covers 1

fresh_project project
printf '\npub fn negative_test() {\n  assert project.sign(-1) == "negative"\n}\n' >>test/project_test.gleam
printf '\npub fn zero_test() {\n  assert project.sign(0) == "positive"\n}\n' >>test/project_test.gleam
check "gleam-cover, two tests chosen" covers_the_chosen_tests

fresh_project project
echo 'broken(' >>src/project.gleam
check "gleam-cover, the code doesn't compile" covers_nothing

fresh_project lookup
check "without the c kit, a project that depends on sqlight fails to build for lack of a compiler" has_no_compiler

fresh_project project
check "the gleam kit's build passes, and fails on a warning" builds_without_warnings

fresh_project project
check "the gleam kit's test passes, and fails when a test does" tests_the_project

fresh_project project
check "the gleam kit's unitest fails only for a package with tests and no unitest" asks_for_unitest

fresh_project project
check "the gleam kit's format formats a file" formats_a_file

fresh_project project
check "the gleam kit's command for one named test runs that test and no other" runs_the_named_test

check "tarnish is the kit's" come_from /usr/local/bin tarnish
check "tarnish is the release the kit's YAML names" is_the_release_asked_for tarnish gleam tarnishVersion
check "the gleam kit's lint finds what the project's rules ask for, and nothing else" lints_by_the_projects_rules
check "the gleam kit's lint fails when a package can't be downloaded, and names it" refuses_to_lint_when_a_package_cant_be_downloaded
check "the gleam kit's lint passes and fails a project by the default rules, and a project can turn off one rule alone" lints_by_the_kits_defaults
check "the gleam kit's lint finds a secret in the logs by the default rules" finds_a_logged_secret_by_the_defaults
check "the gleam kit's lint takes the commented example of abbreviation once uncommented" lints_by_the_abbreviation_example
check "the default rules hold when appended to a gleam.toml with no final newline" lints_by_the_defaults_after_an_unended_line

check "the gleam kit's lint shows its problems next to the code on GitHub, and only there" shows_problems_next_to_the_code_on_github
check "the lint workflow refuses a folder with no gleam.toml, and names it" lint_workflow_refuses_a_folder_with_no_project
check "the lint workflow discards a build that is a link" lint_workflow_discards_a_link_at build
check "the lint workflow discards a build that holds a link" lint_workflow_discards_a_link_at build/packages/packages.toml packages.toml
check "the lint workflow refuses a project whose manifest.toml is a link" lint_workflow_refuses_a_linked_manifest
check "the lint workflow refuses it before it downloads the programs" \
  lint_workflow_refuses_a_linked_manifest ci_lint_with_no_programs
check "the lint workflow refuses an architecture it has no programs for, and names it" lint_workflow_refuses_an_unknown_architecture
check "the lint workflow runs the kit's lint in the folder given" lints_for_the_workflow
check "download.sh refuses an archive with another version of gleam, and says so" \
  fails_saying "the archive isn't gleam 2.0.0" download_with GLEAM_VERSION=2.0.0
check "download.sh installs gleam and tarnish with the checksums given, and refuses either with another" refuses_an_archive_with_another_checksum
check "download.sh refuses to run without each value it needs, and names it" names_the_variable_that_is_missing
check "download.sh refuses an architecture it has no programs for, and names it" \
  fails_saying 'unsupported TARGETARCH: riscv64' download_with TARGETARCH=riscv64
check "the lint workflow refuses a checks.yaml with no lint" lint_workflow_refuses_checks_with_no_lint

check "the standards are a rule for Gleam files" rule_is_the_standards
check "no two rules of the Gleam standards have the same number" gleam_rules_have_unique_numbers
check "Gleam standards with a number twice are refused" refused gleam_rules_have_unique_numbers \
  "sed -i 's/^43\\. /42. /' gleam/CODING_STANDARDS.md"
check "missing Gleam standards are refused" refused gleam_rules_have_unique_numbers \
  "rm gleam/CODING_STANDARDS.md"
check "empty Gleam standards are refused" refused gleam_rules_have_unique_numbers \
  ": >gleam/CODING_STANDARDS.md"

check "gleam.run is only read" is_only_read https://gleam.run/
check "hex.pm is only read" is_only_read https://hex.pm/
check "repo.hex.pm is only read" is_only_read https://repo.hex.pm/
check "hexdocs.pm is only read" is_only_read https://hexdocs.pm/

exit "$failed"
