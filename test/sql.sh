#!/bin/sh
# Tests the sql kit. Run it inside the sandbox that sql.sbxenv.yaml declares:
# see README.md.
. "$(dirname "$0")/lib.sh"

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
    [ "$(without_network gleam run)" = "Dune has 412 pages and is in print" ]
}

# AUTOINCREMENT is SQLite's own: the dialect is the one .sqruff names.
sqruff_lints_and_formats() (
  mkdir "$tmp/sqruff" && cd "$tmp/sqruff" &&
    printf '%s\n' '[sqruff]' 'dialect = sqlite' >.sqruff &&
    printf '%s\n' 'CREATE TABLE books (' '    id INTEGER PRIMARY KEY AUTOINCREMENT,' '    title TEXT NOT NULL' ');' >good.sql &&
    echo 'SELECT title from  books;' >bad.sql &&
    without_network sqruff lint good.sql &&
    ! without_network sqruff lint bad.sql &&
    without_network sqruff fix bad.sql &&
    [ "$(cat bad.sql)" = 'SELECT title FROM books;' ] &&
    without_network sqruff lint bad.sql
)

# With one of these templaters, a project's .sqruff could make linting run the
# project's code.
sqruff_loads_no_python() {
  templaters=$(sqruff templaters 2>&1)
  status=$?
  printf '%s\n' "$templaters"
  [ "$status" -eq 0 ] && ! printf '%s\n' "$templaters" | grep -qiE 'python|jinja|dbt'
}

# sql_project: a new git repository, as the current folder, that ignores build/,
# where a dependency's SQL is.
sql_project() {
  cd "$(mktemp -d "$tmp/sql.XXXXXX")" &&
    git init -q &&
    echo build/ >.gitignore &&
    mkdir build &&
    echo 'SELECT title from  books;' >build/dependency.sql
}

names_its_dialect() { printf '%s\n' '[sqruff]' 'dialect = sqlite' >.sqruff; }

# The project's own SQL is what git tracks and what is new and not ignored.
sql_checks_take_the_projects_own() (
  sql_project && names_its_dialect &&
    mkdir queries &&
    echo 'SELECT title from  books;' | tee tracked.sql >'queries/new one.sql' &&
    git add tracked.sql &&
    ! run_check sql lint &&
    run_check sql format &&
    [ "$(cat tracked.sql)" = 'SELECT title FROM books;' ] &&
    [ "$(cat 'queries/new one.sql')" = 'SELECT title FROM books;' ] &&
    [ "$(cat build/dependency.sql)" = 'SELECT title from  books;' ] &&
    run_check sql lint
)

# sqruff can't guess the dialect: the checks ask for the file that names it.
sql_checks_ask_for_a_dialect() (
  sql_project &&
    echo 'SELECT title from  books;' >bad.sql || return 1
  for name in lint format; do
    ! run_check sql "$name" >said 2>&1 || return 1
    cat said
    grep -F .sqruff said | grep -q dialect || return 1
  done
  [ "$(cat bad.sql)" = 'SELECT title from  books;' ]
)

# A dependency's SQL is there, and no .sqruff.
sql_checks_pass_without_sql() (
  sql_project && run_check sql lint && run_check sql format
)

# A file that git tracks and that is gone from the folder is no file to check.
sql_checks_pass_over_a_file_gone() (
  sql_project &&
    echo 'SELECT title from  books;' >gone.sql &&
    git add gone.sql &&
    rm gone.sql &&
    run_check sql lint && run_check sql format &&
    names_its_dialect &&
    echo 'SELECT title from  books;' >bad.sql &&
    run_check sql format &&
    [ "$(cat bad.sql)" = 'SELECT title FROM books;' ] &&
    [ ! -e gone.sql ] &&
    run_check sql lint
)

# A link's target may be outside the project, or a dependency's: neither is the
# project's own SQL.
sql_checks_pass_over_links() (
  sql_project && names_its_dialect &&
    ln -s build/dependency.sql link.sql &&
    git add link.sql &&
    run_check sql lint && run_check sql format &&
    [ -L link.sql ] &&
    [ "$(cat build/dependency.sql)" = 'SELECT title from  books;' ]
)

# A file that sqruff can't parse wasn't checked: that is no pass.
sql_lint_fails_what_is_no_sql() (
  sql_project && names_its_dialect &&
    echo 'This is no SQL.' >prose.sql &&
    ! run_check sql lint
)

# With no git to say which files are the project's, nothing is checked: that is
# no pass.
sql_checks_fail_outside_git() (
  sql_project && names_its_dialect &&
    rm -rf .git &&
    ! run_check sql lint && ! run_check sql format
)

# Git finds the repository, and can't read which files it tracks.
sql_checks_fail_with_a_corrupt_index() (
  sql_project && names_its_dialect &&
    echo broken >.git/index &&
    git rev-parse --git-dir &&
    ! run_check sql lint && ! run_check sql format
)

sql_skill_is_the_sql_kits() {
  [ -d /opt/sql/skills/sql-squirrel-parrot ] && [ ! -e /opt/gleam/skills/sql-squirrel-parrot ]
}

brings_the_client_alone() {
  cat /opt/sql/packages.txt && [ "$(sed 's/[: ].*//' /opt/sql/packages.txt)" = sqlite3 ]
}

# getcap also succeeds for a file it can't reach, and prints why.
gives_no_power() {
  ls -l "$1"
  [ "$(find "$1" -uid 0 -gid 0 ! -perm /6022)" = "$1" ] || return 1
  capabilities=$(/usr/sbin/getcap "$1" 2>&1)
  [ -z "$capabilities" ] || { echo "$capabilities"; return 1; }
}

check "sqlc runs" sqlc version
check "sqlite3 runs" sqlite3 --version
check "the sql kit lists its packages, Debian's and none of the image's" packages_are_debians sql sqlite3
check "the sql kit brings the client of SQLite and no other package" brings_the_client_alone
for program in /usr/bin/sqlite3 /usr/local/bin/sqlc /usr/local/bin/sqruff; do
  check "$(basename "$program") is root's, only root can write it, and it runs with no other's powers" gives_no_power "$program"
done
check "sqruff is the kit's" come_from /usr/local/bin sqruff
check "sqruff is the release the kit's YAML names" is_the_release_asked_for sqruff sql sqruffVersion
check "sqruff lints and formats SQLite's SQL, with no network" sqruff_lints_and_formats
check "sqruff has no templater that runs Python" sqruff_loads_no_python
check "the sql kit's checks take the project's own SQL, and no dependency's" sql_checks_take_the_projects_own
check "the sql kit's checks fail in a project with SQL and no .sqruff" sql_checks_ask_for_a_dialect
check "the sql kit's checks pass in a project with no SQL of its own" sql_checks_pass_without_sql
check "the sql kit's checks pass over a file that git tracks and is gone" sql_checks_pass_over_a_file_gone
check "the sql kit's checks pass over links, and leave their targets as they are" sql_checks_pass_over_links
check "the sql kit's checks fail a file that isn't SQL, in lint" sql_lint_fails_what_is_no_sql
check "the sql kit's checks fail outside a git repository" sql_checks_fail_outside_git
check "the sql kit's checks fail in a repository whose index is corrupt" sql_checks_fail_with_a_corrupt_index

fresh_project lookup
check "a project that depends on sqlight builds and queries, fetching only its packages" queries_sqlite

fresh_project catalogue
check "parrot generates a module from a .sql file and a SQLite database, with no download" generates_queries

check "the sql skill comes with the sql kit, not the gleam kit" sql_skill_is_the_sql_kits

exit "$failed"
