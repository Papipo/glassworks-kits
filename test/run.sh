#!/bin/sh
# Tests the kits. Run it inside the sandbox that sbxenv.yaml declares: see README.md.
. "$(dirname "$0")/lib.sh"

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

# A package in C, sqlight's driver, is compiled with what the kits bring: the
# project's packages come from hex, and then nothing else is fetched.
queries_sqlite() {
  gleam deps download &&
    without_network gleam build &&
    [ "$(without_network gleam run)" = "sqlite says 42" ]
}

# parrot looks for sqlc in the project's build folder and nowhere else: a link
# there to the kit's saves it the download, which this sandbox doesn't allow.
# The generated module then runs its queries on sqlight, through the module
# that the skill gives a project to copy in: the first Gleam in it.
generates_queries() {
  gleam deps download &&
    sqlite3 catalogue.db <schema.sql &&
    mkdir -p build/.parrot &&
    ln -s "$(command -v sqlc)" build/.parrot/sqlc &&
    without_network gleam run -m parrot -- --sqlite catalogue.db &&
    [ -L build/.parrot/sqlc ] &&
    awk '/^```gleam$/ { n++; on = n == 1; next } /^```$/ { on = 0 } on' \
      "$root/sql/skills/sql-squirrel-parrot/SKILL.md" >src/catalogue/parameter.gleam &&
    cp run/catalogue.gleam src/ &&
    [ "$(without_network gleam run)" = "Dune has 412 pages" ]
}

# The c kit's README gives the size the kit's image says it adds. The figure
# is amd64's: on another architecture there is nothing to compare.
readme_gives_the_size() {
  size=$(cat /opt/c/megabytes) || return 1
  echo "the c kit adds $size MB"
  [ "$(uname -m)" != x86_64 ] || grep -q "^It adds $size MB to the image on amd64\.$" "$root/c/README.md"
}

# The c and sql kits take Ubuntu's packages for one sandbox: from the same
# image and the same snapshot of the archive.
kits_agree_on_ubuntu() {
  for arg in ubuntuDigest snapshot; do
    [ "$(grep -A1 "^  $arg:" "$root/c/c.yaml")" = "$(grep -A1 "^  $arg:" "$root/sql/sql.yaml")" ] || return 1
  done
}

sql_skill_is_the_sql_kits() {
  [ -d /opt/sql/skills/sql-squirrel-parrot ] && [ ! -e /opt/gleam/skills/sql-squirrel-parrot ]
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

fresh_project project
check "gleam test passes" gleam test
check "rebar3 runs" rebar3 --version
check "cc compiles a C program, which runs" compiles_c
check "the c kit's README gives the size it adds" readme_gives_the_size
check "gleam-cover, tests pass" covers 0

fresh_project project
sed -i 's/== "positive"/== "negative"/' test/project_test.gleam
check "gleam-cover, a test fails" covers 1

fresh_project project
echo 'broken(' >>src/project.gleam
check "gleam-cover, the code doesn't compile" covers_nothing

fresh_project lookup
check "a project that depends on sqlight builds and queries, fetching only its packages" queries_sqlite

check "sqlc runs" sqlc version
check "sqlite3 runs" sqlite3 --version
fresh_project catalogue
check "parrot generates a module from a .sql file and a SQLite database, with no download" generates_queries
check "the c and sql kits take the same Ubuntu" kits_agree_on_ubuntu
check "the sql skill comes with the sql kit, not the gleam kit" sql_skill_is_the_sql_kits

check "the standards are a rule for Gleam files" rule_is_the_standards
check "the kits allow hosts by name and ask sbx for no more" kits_ask_for_no_more
for skill in "$root"/*/skills/*/; do
  name=$(basename "$skill")
  check "skill $name" diff -r "$skill" "$HOME/.claude/skills/$name/"
done

exit "$failed"
