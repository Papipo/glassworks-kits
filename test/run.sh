#!/bin/sh
# Tests the kits. Run it inside the sandbox that sbxenv.yaml declares: see README.md.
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

# sql_check NAME: runs that check or action as the sql kit's checks.yaml has it,
# in the current folder and with no network.
sql_check() {
  command=$(awk -v name="  - name: $1" '
    /^  - name: / { on = $0 == name; script = 0 }
    on && script && sub(/^        /, "") { print }
    on && /^      - \|$/ { script = 1 }
  ' "$root/sql/checks.yaml") && [ -n "$command" ] || { echo "no script of $1"; return 1; }
  without_network sh -c "$command"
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
    ! sql_check lint &&
    sql_check format &&
    [ "$(cat tracked.sql)" = 'SELECT title FROM books;' ] &&
    [ "$(cat 'queries/new one.sql')" = 'SELECT title FROM books;' ] &&
    [ "$(cat build/dependency.sql)" = 'SELECT title from  books;' ] &&
    sql_check lint
)

# sqruff can't guess the dialect: the checks ask for the file that names it.
sql_checks_ask_for_a_dialect() (
  sql_project &&
    echo 'SELECT title from  books;' >bad.sql || return 1
  for name in lint format; do
    ! sql_check "$name" >said 2>&1 || return 1
    cat said
    grep -F .sqruff said | grep -q dialect || return 1
  done
  [ "$(cat bad.sql)" = 'SELECT title from  books;' ]
)

# A dependency's SQL is there, and no .sqruff.
sql_checks_pass_without_sql() (
  sql_project && sql_check lint && sql_check format
)

# A file that git tracks and that is gone from the folder is no file to check.
sql_checks_pass_over_a_file_gone() (
  sql_project &&
    echo 'SELECT title from  books;' >gone.sql &&
    git add gone.sql &&
    rm gone.sql &&
    sql_check lint && sql_check format &&
    names_its_dialect &&
    echo 'SELECT title from  books;' >bad.sql &&
    sql_check format &&
    [ "$(cat bad.sql)" = 'SELECT title FROM books;' ] &&
    [ ! -e gone.sql ] &&
    sql_check lint
)

# A link's target may be outside the project, or a dependency's: neither is the
# project's own SQL.
sql_checks_pass_over_links() (
  sql_project && names_its_dialect &&
    ln -s build/dependency.sql link.sql &&
    git add link.sql &&
    sql_check lint && sql_check format &&
    [ -L link.sql ] &&
    [ "$(cat build/dependency.sql)" = 'SELECT title from  books;' ]
)

# A file that sqruff can't parse wasn't checked: that is no pass.
sql_lint_fails_what_is_no_sql() (
  sql_project && names_its_dialect &&
    echo 'This is no SQL.' >prose.sql &&
    ! sql_check lint
)

# With no git to say which files are the project's, nothing is checked: that is
# no pass.
sql_checks_fail_outside_git() (
  sql_project && names_its_dialect &&
    rm -rf .git &&
    ! sql_check lint && ! sql_check format
)

# Git finds the repository, and can't read which files it tracks.
sql_checks_fail_with_a_corrupt_index() (
  sql_project && names_its_dialect &&
    echo broken >.git/index &&
    git rev-parse --git-dir &&
    ! sql_check lint && ! sql_check format
)

# readme_gives_the_size KIT: the kit's README gives the size its image says it
# adds. The figure is amd64's: on another architecture there is nothing to
# compare.
readme_gives_the_size() {
  size=$(cat "/opt/$1/megabytes") || return 1
  echo "the $1 kit adds $size MB"
  [ "$(uname -m)" != x86_64 ] || grep -q "^It adds $size MB to the image on amd64\.$" "$root/$1/README.md"
}

# kits_agree KIT KIT ARG...: the two kits, made for one sandbox, have the same
# default for each arg.
kits_agree() {
  one=$1 other=$2
  shift 2
  for arg; do
    value=$(arg "$one" "$arg")
    # An arg that neither has would compare as equal.
    [ -n "$value" ] && [ "$value" = "$(arg "$other" "$arg")" ] || return 1
  done
}

# arg KIT NAME: the default of that arg in the kit's YAML.
arg() {
  awk -v name="  $2:" '$0 == name { on = 1 } on && /^    default:/ { gsub(/"/, ""); print $2; exit }' "$root/$1/$1.yaml"
}

# come_from FOLDER PROGRAM...: the PATH gives each program from that folder.
come_from() {
  folder=$1
  shift
  for program; do
    [ "$(command -v "$program")" = "$folder/$program" ] || { echo "$program: $(command -v "$program")"; return 1; }
  done
}

# is_the_release_asked_for PROGRAM [KIT ARG]: it says it is the version that the
# kit's YAML gives: that of the kit of its name, in version, unless told
# otherwise. Node writes a v before its own, and sqruff its name.
is_the_release_asked_for() {
  got=$("$1" --version) && got=${got##* } && [ "${got#v}" = "$(arg "${2:-$1}" "${3:-version}")" ]
}

# fetch goes through the sandbox's proxy to the host the kit allows.
node_fetches() {
  [ "$(node -e 'fetch("https://registry.npmjs.org/is-number/7.0.0").then((r) => r.json()).then((p) => console.log(p.version))')" = 7.0.0 ]
}

installs_npm_packages() {
  npm ci &&
    [ "$(node main.js)" = '"42" is a number: true, "forty-two": false' ]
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

python_is_the_images() {
  come_from /usr/bin python python3 uv uvx &&
    [ "$(python3 -c 'import sys; print(sys.prefix)')" = /usr ]
}

# As the python kit's context says, on the image's interpreter and no other.
tests_a_python_project() {
  uv venv --system-site-packages --python /usr/bin/python3 &&
    uv run --frozen pytest &&
    [ "$(uv run --frozen python -c 'import sys; print(sys.base_prefix)')" = /usr ]
}

# python_runs NAME: runs the command that the python kit's checks.yaml has for
# that check or action, a list on one line. An item with a comma in it is one
# this can't read.
python_runs() (
  command=$(awk -v name="  - name: $1" '
    /^  - name: / { on = $0 == name }
    on && sub(/^    command: \[/, "") && sub(/\]$/, "") { gsub(/, /, "\n"); gsub(/"/, ""); print }
  ' "$root/python/checks.yaml")
  [ -n "$command" ] || { echo "no command: $1"; return 1; }
  # Each line is an argument, taken as it is.
  set -f
  IFS='
'
  set -- $command
  "$@"
)

# The environment is on the image's interpreter, holds what uv.lock lists, and
# sees the libraries that the python-ml kit put beside the interpreter. The
# second install finds it there, as every one after the first does.
python_installs() {
  [ ! -e .venv ] &&
    python_runs install &&
    python_runs install &&
    [ "$(.venv/bin/python -c 'import sys; print(sys.prefix, sys.base_prefix)')" = "$PWD/.venv /usr" ] &&
    [ -x .venv/bin/pytest ] && [ -x .venv/bin/ruff ] &&
    .venv/bin/python -c 'import importlib.util; assert importlib.util.find_spec("torch")'
}

# ruff_formats COMMAND...: the command formats a file of the current folder.
ruff_formats() {
  echo "x = { 'a':1 }" >badly.py &&
    "$@" &&
    [ "$(cat badly.py)" = 'x = {"a": 1}' ]
}

interpreter_takes_nothing() {
  .venv/bin/python -c 'import pytest' &&
    ! python3 -c 'import pytest' &&
    ! uv pip install --python /usr/bin/python3 pytest==9.0.3 2>"$tmp/refusal" &&
    grep -E 'Permission denied|externally managed' "$tmp/refusal"
}

# Which versions there are is for the index to say; uv run --frozen never asks
# it, for uv.lock has the addresses of the files.
uv_asks_the_index() {
  echo 'pytest==9.0.3' | uv pip compile --no-cache --no-deps - | grep -xF 'pytest==9.0.3'
}

imports_the_libraries() {
  without_network python3 -c '
import gymnasium, onnx, onnxruntime, onnxscript, sb3_contrib, stable_baselines3, torch
for library in gymnasium, onnx, onnxruntime, onnxscript, sb3_contrib, stable_baselines3, torch:
    assert library.__file__.startswith("/opt/python-ml/site-packages/"), library.__file__
assert not torch.cuda.is_available()
'
}

# Every package of the python-ml kit, not only those its pyproject.toml names.
libraries_are_the_versions_required() {
  awk '/^[a-z0-9]/ { print $1 }' "$root/python-ml/requirements.txt" | LC_ALL=C sort >"$tmp/required" &&
    [ -s "$tmp/required" ] &&
    LC_ALL=C sort /opt/python-ml/versions.txt | diff "$tmp/required" -
}

agent_cannot_write_the_libraries() {
  line="$(python3 -c 'import sysconfig; print(sysconfig.get_path("purelib"))')/python-ml.pth"
  [ -f "$line" ] && [ -d /opt/python-ml/site-packages ] || return 1
  ! find /opt/python-ml "$line" -writable | grep .
}

# The python-ml kit's image takes no file but those its requirements.txt has the
# hash of: every requirement there is one version with a hash, and every install
# of the dockerfile asks for them and builds nothing from source, whose build
# dependencies have no hash there.
libraries_are_held_to_hashes() {
  awk '
    function end() { if (requirement != "" && !hashed) { print "no hash: " requirement; bad = 1 } }
    /^ *#/ { next }
    /^ +--hash=sha256:[0-9a-f]+( \\)?$/ { hashed = 1; next }
    { end(); requirement = $0; hashed = 0; if (!/^[a-z0-9-]+==[^ ]+ ;/) { print "not one version: " $0; bad = 1 } }
    END { end(); exit bad || requirement == "" }
  ' "$root/python-ml/requirements.txt" || return 1
  # One command a line, without the comments.
  installs=$(awk '/^ *#/ { next } sub(/\\$/, "") { printf "%s", $0; next } { print }' "$root/python-ml/python-ml.dockerfile" |
    tr ';&|' '\n\n\n' | grep 'pip.* install') || return 1
  ! printf '%s\n' "$installs" | grep -v -e ' --require-hashes' || return 1
  ! printf '%s\n' "$installs" | grep -v -e ' --only-binary :all:'
}

# The python-ml kit's requirements.txt is what its uv.lock exports, but for the
# comments in the two lines at its top, which name the command. It is plain text
# first: uv ends a comment at a carriage return, where sed sees one line.
# --locked refuses a uv.lock that pyproject.toml has moved on from, but takes the
# lock's word for each package's dependencies and hashes: a package added to
# uv.lock and requirements.txt alike passes. So a change to uv.lock is read, or
# made again, in review.
requirements_are_the_locks() {
  plain_text "$root/python-ml/requirements.txt" || return 1
  (cd "$root/python-ml" && without_network uv export --locked --no-emit-project --format requirements.txt --no-header) >"$tmp/exported" &&
    sed '1,2{/^#/d;}' "$root/python-ml/requirements.txt" | diff "$tmp/exported" -
}

# The project's own environment, made as the python kit's context says, takes
# torch from the kit.
project_sees_the_libraries() {
  uv venv --system-site-packages --python /usr/bin/python3 &&
    [ "$(without_network uv run --frozen --no-dev python -c 'import sys, torch; print(sys.prefix, torch.__file__)')" = "$PWD/.venv /opt/python-ml/site-packages/torch/__init__.py" ]
}

# Layer 1 of a PSD is the first of its own: 0 is all of them, flattened.
reads_a_psd_layer() (
  mkdir "$tmp/psd" && cd "$tmp/psd" &&
    magick -size 8x8 xc:red -size 8x8 xc:blue t.psd &&
    [ "$(magick identify -format '%m ' t.psd)" = "PSD PSD " ] &&
    [ "$(magick 't.psd[1]' -format '%[pixel:p{0,0}]' info:)" = "srgb(0,0,255)" ]
)

# compare exits with 1 for images that differ, and with 2 when it can't tell.
compares_images() (
  mkdir "$tmp/compare" && cd "$tmp/compare" &&
    magick -size 8x8 xc:red red.png &&
    magick -size 8x8 xc:blue blue.png &&
    magick compare -metric AE red.png red.png null: || return 1
  magick compare -metric AE red.png blue.png null:
  [ $? -eq 1 ]
)

writes_a_webp() (
  mkdir "$tmp/webp" && cd "$tmp/webp" &&
    magick -size 8x8 xc:red -profile /usr/share/color/icc/ghostscript/srgb.icc red.png &&
    [ -n "$(magick identify -format '%[profile:icc]' red.png)" ] &&
    cwebp -quiet red.png -o red.webp &&
    webpinfo -quiet red.webp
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

# Whether magick fails says nothing: after the refusal it draws the text as given.
refuses_a_file_as_a_caption() {
  echo "a file's text" >"$tmp/caption"
  magick "label:@$tmp/caption" "$tmp/caption.png" 2>"$tmp/refusal"
  cat "$tmp/refusal"
  grep -q 'not allowed by the security policy' "$tmp/refusal"
}

# magick_is_capped RESOURCE LIMIT: that is the limit it says it has.
magick_is_capped() {
  magick -list resource >"$tmp/resources" && cat "$tmp/resources" && grep -qE "^  $1: $2\$" "$tmp/resources"
}

ghostscript_is_not_here() {
  ! command -v gs &&
    [ -s /opt/image-tools/packages.txt ] &&
    ! grep '^ghostscript' /opt/image-tools/packages.txt
}

# The image's dpkg knows none of the packages the image-tools kit lists: the kit
# brings only what the image lacks. All of them are Debian's own: a package
# rebuilt for the hardened image has dhi in its version.
image_tools_are_debians() {
  list=/opt/image-tools/packages.txt
  for package in imagemagick webp libgs-common; do
    grep "^$package " "$list" || return 1
  done
  ! grep dhi "$list" || return 1
  cut -d' ' -f1 "$list" | while read -r package; do
    ! dpkg-query -W "$package" 2>/dev/null || return 1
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
    # Its globs need the * that a kit is refused, so it may hold nothing of a kit.
    # An option such as uv --allow-existing is no key.
    FILENAME ~ /\/checks\.yaml$/ {
      line = $0
      gsub(/ --allow-/, " ", line)
      if (line ~ /schemaVersion|kind|capabilities|type:|allow|!|\\[xuU]/) no()
      next
    }
    /[*!]|\\[xuU]/ { no() }
    /type:/ { hosts = 0; if ($0 !~ /^  - type: com\.docker\.sandbox\/(network-policy@1|agent-skills@1|agent-skill@1|agent-context@2)$/) no(); next }
    /allow/ { hosts = 1; if ($0 !~ /^ *allow:$/) no(); next }
    hosts && /^ *-/ { if ($0 !~ /^ *- [a-z0-9.-]+$/) no(); next }
    { hosts = 0 }
  ' "$root"/*/*.yaml | grep .
}

# The glassworks kit's agents: name, model, effort, tools. Haiku is never for
# reviews, those that judge can't edit, and one that names no tools gets them all.
agents() {
  cat <<'END'
chores|haiku||Read, Grep, Glob, Edit, Write, Bash
implementer|opus|medium|Read, Grep, Glob, Edit, Write, Bash, Skill
planner|opus|medium|Read, Grep, Glob, Bash
reviewer|opus|medium|Read, Grep, Glob, Bash
scout|haiku||Read, Grep, Glob
security-reviewer|opus|medium|Read, Grep, Glob, Bash
END
}

# header FILE: its header's lines.
header() { awk 'NR > 1 && /^---$/ { exit } NR > 1 { print }' "$1"; }

# runs_no_command FILE...: Claude runs the commands a skill's text gives this way
# before reading it.
runs_no_command() { ! grep -F -e '!`' -e '```!' "$@"; }

# plain_text FILE...: printable ASCII, tabs and newlines only. Another byte,
# such as a carriage return or a Unicode line break, may split a line for Claude
# where the checks here see one, or hide text from whoever reviews it.
plain_text() {
  for file; do
    [ "$(LC_ALL=C tr -d '\011\012\040-\176' <"$file" | wc -c)" = 0 ] || { echo "$file"; return 1; }
  done
}

# Each agent is in the table, with its model, effort and tools.
agents_are_as_listed() {
  agents | while IFS='|' read -r name model effort tools; do
    head="$(header "$root/glassworks/agents/$name.md")" &&
      printf '%s\n' "$head" | grep -qxF "name: $name" &&
      printf '%s\n' "$head" | grep -qxF "model: $model" &&
      printf '%s\n' "$head" | grep -qxF "tools: $tools" &&
      if [ -n "$effort" ]; then printf '%s\n' "$head" | grep -qxF "effort: $effort"; else ! printf '%s\n' "$head" | grep -q '^effort: '; fi ||
      { echo "$name"; return 1; }
  done
}

# An agent's header can also hold hooks, MCP servers or a permission mode, which
# run on the host where glassworks' bin/setup-user installs it.
agents_ask_for_no_more() {
  [ -d "$root/glassworks/agents" ] && [ ! -L "$root/glassworks/agents" ] || return 1
  [ "$(cd "$root/glassworks/agents" && ls)" = "$(agents | sed 's/|.*/.md/')" ] || return 1
  find "$root/glassworks/agents" -mindepth 1 \( ! -type f -o ! -name '*.md' -o -name '.*' \) | grep . && return 1
  runs_no_command "$root"/glassworks/agents/*.md && plain_text "$root"/glassworks/agents/*.md || return 1
  ! awk '
    function no() { print FILENAME ": " $0 }
    FNR == 1 { head = ($0 == "---"); if (!head) no(); next }
    head && /^---$/ { head = 0; next }
    !head { next }
    # Claude ends the header at the first --- anywhere.
    /---/ { no() }
    # A parser takes either of two lines for one key.
    { key = $0; sub(/:.*/, "", key); if (seen[FILENAME, key]++) no() }
    !/^(name|description|model|effort|tools): / && $0 != "skills: [glassworks-agents]" { no() }
  ' "$root"/glassworks/agents/*.md | grep .
}

# The agents' skill goes to the host with them, and a skill's header can hold
# hooks or tools allowed without asking: it holds a name and a description,
# and runs no command.
skill_asks_for_no_more() {
  [ ! -L "$root/glassworks/skills" ] &&
    [ "$(cd "$root/glassworks/skills" && find . ! -type d)" = ./glassworks-agents/SKILL.md ] &&
    [ ! -L "$root/glassworks/skills/glassworks-agents/SKILL.md" ] || return 1
  runs_no_command "$root/glassworks/skills/glassworks-agents/SKILL.md" &&
    plain_text "$root/glassworks/skills/glassworks-agents/SKILL.md" || return 1
  ! awk '
    function no() { print FILENAME ": " $0 }
    NR == 1 { if ($0 != "---") no(); next }
    /^---$/ { exit }
    /---/ { no() }
    !/^(name|description): / { no() }
    /^name: / && $0 != "name: glassworks-agents" { no() }
  ' "$root/glassworks/skills/glassworks-agents/SKILL.md" | grep .
}

agents_load_what_they_share() {
  for agent in "$root"/glassworks/agents/*.md; do
    header "$agent" | grep -qxF 'skills: [glassworks-agents]' || { basename "$agent"; return 1; }
  done
}

# refused CHECK CHANGE: CHECK passes on a copy of the glassworks, node and
# python-ml kits and fails once the shell command CHANGE alters it, so a check
# weakened by mistake shows, and one that can't run doesn't count as refusing.
refused() {
  rm -rf "$tmp/copy"
  mkdir "$tmp/copy"
  cp -R "$root/glassworks" "$root/node" "$root/python-ml" "$tmp/copy/"
  (root="$tmp/copy" && "$1") >/dev/null 2>&1 || return 1
  (cd "$tmp/copy" && sh -c "$2") || return 1
  ! (root="$tmp/copy" && "$1") >/dev/null 2>&1
}

fresh_project project
check "gleam test passes" gleam test
check "rebar3 runs" rebar3 --version
check "cc compiles a C program, which runs" compiles_c
check "the c kit's README gives the size it adds" readme_gives_the_size c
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
check "a project that depends on sqlight builds and queries, fetching only its packages" queries_sqlite

check "sqlc runs" sqlc version
check "sqlite3 runs" sqlite3 --version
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
fresh_project catalogue
check "parrot generates a module from a .sql file and a SQLite database, with no download" generates_queries
check "the c and sql kits take the same Ubuntu" kits_agree c sql ubuntuDigest snapshot
check "the sql skill comes with the sql kit, not the gleam kit" sql_skill_is_the_sql_kits

check "node, npm, npx and corepack are the kit's" come_from /usr/local/bin node npm npx corepack
check "node is the release the kit's YAML names" is_the_release_asked_for node
check "npx --no runs a project's program, and installs none" npx_runs_only_the_projects
check "corepack runs" corepack --version
check "node fetches from the registry" node_fetches
fresh_project numbers
check "a project installs its packages with npm ci, and runs" installs_npm_packages

check "bun and bunx are the kit's" come_from /usr/local/bin bun bunx
check "bun is the release the kit's YAML names" is_the_release_asked_for bun
check "bun bundles a client into one file" bundles_a_client
check "bunx runs a project's program" bunx_runs_a_program

check "python and uv are the image's" python_is_the_images
fresh_project greeting
check "a Python project's environment is made from its uv.lock, and its tests pass" tests_a_python_project
check "ruff checks a Python project" uv run --frozen ruff check
check "ruff formats a Python project" ruff_formats uv run --frozen ruff format
check "the image's interpreter takes no package" interpreter_takes_nothing
check "uv finds a package in PyPI's index" uv_asks_the_index
fresh_project greeting
check "the python kit's install makes a project's environment on the image's interpreter" python_installs
check "the python kit's test passes" python_runs test
check "the python kit's lint passes" python_runs lint
check "the python kit's format formats a file" ruff_formats python_runs format

check "the machine learning libraries import in the image's interpreter, with no network" imports_the_libraries
check "the python-ml kit's libraries are the versions its requirements.txt names" libraries_are_the_versions_required
check "the agent can write none of the python-ml kit's files" agent_cannot_write_the_libraries
fresh_project greeting
check "a Python project's environment imports torch, with no download" project_sees_the_libraries
check "the python-ml kit's README gives the size it adds" readme_gives_the_size python-ml

check "ImageMagick, by its IM6 names too, and the webp tools are in /usr/bin" come_from /usr/bin \
  magick convert identify montage compare composite mogrify cwebp dwebp gif2webp img2webp webpinfo webpmux
check "magick reads a layer of a PSD" reads_a_psd_layer
check "magick compares two images" compares_images
check "an image with Ghostscript's sRGB profile becomes a webp" writes_a_webp
check "magick refuses an input given as a URL" refuses_urls
check "magick refuses to read a file into a caption" refuses_a_file_as_a_caption
check "magick's width limit is 32000 pixels" magick_is_capped Width '32(000P|KP)'
check "magick's height limit is 32000 pixels" magick_is_capped Height '32(000P|KP)'
check "magick's area limit is 256 MP" magick_is_capped Area 256MP
check "magick's memory limit is 1 GiB" magick_is_capped Memory 1GiB
check "magick's map limit is 2 GiB" magick_is_capped Map 2GiB
check "magick's disk limit is 2 GiB" magick_is_capped Disk 2GiB
check "Ghostscript itself doesn't come with its profiles" ghostscript_is_not_here
check "the image-tools kit lists its packages, Debian's and none of the image's" image_tools_are_debians
check "the image-tools kit's README gives the size it adds" readme_gives_the_size image-tools
check "the image-tools and python-ml kits are made in the same image" kits_agree image-tools python-ml imageDigest

check "the standards are a rule for Gleam files" rule_is_the_standards
check "the kits allow hosts by name and ask sbx for no more" kits_ask_for_no_more
check "the python-ml kit's libraries are held to hashes, and none is built from source" libraries_are_held_to_hashes
check "the python-ml kit's requirements.txt is what its uv.lock exports" requirements_are_the_locks
check "a requirements.txt with another version than uv.lock's is refused" refused requirements_are_the_locks \
  "sed -i 's/^numpy==[^ ]*/numpy==0/' python-ml/requirements.txt"
check "a requirement and its hash in place of the two comments of requirements.txt is refused" refused requirements_are_the_locks \
  "sed -i -e '1s/.*/numpy==0 \\\\/' -e '2s/.*/    --hash=sha256:0/' python-ml/requirements.txt"
check "a requirement after a carriage return in a comment of requirements.txt is refused" refused requirements_are_the_locks \
  "sed -i '1s/$/\\rnumpy==0 --hash=sha256:0/' python-ml/requirements.txt"
check "a pyproject.toml that asks for another version than uv.lock's is refused" refused requirements_are_the_locks \
  "sed -i 's/gymnasium==[^\"]*/gymnasium==0/' python-ml/pyproject.toml"
check "a library without a hash is refused" refused libraries_are_held_to_hashes \
  "sed -i '/^numpy==/,/^ *# via/{/--hash=/d}' python-ml/requirements.txt"
check "a library without a version is refused" refused libraries_are_held_to_hashes \
  "sed -i 's/^numpy==[^ ]*/numpy/' python-ml/requirements.txt"
check "an install that asks for no hashes is refused" refused libraries_are_held_to_hashes \
  "sed -i '/^ *#/!s/ --require-hashes//' python-ml/python-ml.dockerfile"
check "an install that may build from source is refused" refused libraries_are_held_to_hashes \
  "sed -i '/^ *#/!s/ --only-binary :all://' python-ml/python-ml.dockerfile"
check "the agents ask for no more than their job" agents_ask_for_no_more
check "the agents' skill asks for no more than a name and a description" skill_asks_for_no_more
check "every agent has its model, effort and tools" agents_are_as_listed
check "every agent preloads the skill glassworks-agents" agents_load_what_they_share
check "an agent asking for a permission mode is refused" refused agents_ask_for_no_more \
  "sed -i '2a permissionMode: bypassPermissions' glassworks/agents/scout.md"
check "a hidden agent is refused" refused agents_ask_for_no_more \
  "printf -- '---\\nname: x\\nhooks: x\\n---\\n' >glassworks/agents/.x.md"
check "a skill allowing tools is refused" refused skill_asks_for_no_more \
  "sed -i '2a allowed-tools: Bash' glassworks/skills/glassworks-agents/SKILL.md"
check "a skill running a command is refused" refused skill_asks_for_no_more \
  "echo '- !\`id\`' >>glassworks/skills/glassworks-agents/SKILL.md"
check "a skill running a command from a block within a line is refused" refused skill_asks_for_no_more \
  "echo '- see \`\`\`!id\`\`\`' >>glassworks/skills/glassworks-agents/SKILL.md"
check "a linked agent is refused" refused agents_ask_for_no_more \
  "mv glassworks/agents/scout.md glassworks/scout.md && ln -s ../scout.md glassworks/agents/scout.md"
check "a linked skill is refused" refused skill_asks_for_no_more \
  "mv glassworks/skills/glassworks-agents/SKILL.md glassworks/SKILL.md && ln -s ../../SKILL.md glassworks/skills/glassworks-agents/SKILL.md"
check "an agent running a command is refused" refused agents_ask_for_no_more \
  "echo '- !\`id\`' >>glassworks/agents/scout.md"
check "a reviewer on Opus only in its text is refused" refused agents_are_as_listed \
  "sed -i '/^model: opus\$/d' glassworks/agents/reviewer.md && echo 'model: opus' >>glassworks/agents/reviewer.md"
check "an agent running a command from a block is refused" refused agents_ask_for_no_more \
  "echo 'see \`\`\`!id\`\`\`' >>glassworks/agents/scout.md"
check "a skill with another file is refused" refused skill_asks_for_no_more \
  "echo id >glassworks/skills/glassworks-agents/run.sh"
check "an agent named other than its file is refused" refused agents_are_as_listed \
  "sed -i 's/^name: scout\$/name: reviewer/' glassworks/agents/scout.md"
check "an agent without tools is refused" refused agents_are_as_listed \
  "sed -i '/^tools: /d' glassworks/agents/chores.md"
check "a reviewer that can edit is refused" refused agents_are_as_listed \
  "sed -i 's/^tools: .*/tools: Read, Grep, Glob, Bash, Edit/' glassworks/agents/reviewer.md"
check "an agent preloading the skill only in its text is refused" refused agents_load_what_they_share \
  "sed -i '/^skills: /d' glassworks/agents/chores.md && echo 'skills: [glassworks-agents]' >>glassworks/agents/chores.md"
check "an agent with a key twice is refused" refused agents_ask_for_no_more \
  "sed -i 's/^model: opus\$/model: opus\\nmodel: haiku/' glassworks/agents/reviewer.md"
check "a linked folder of agents is refused" refused agents_ask_for_no_more \
  "mv glassworks/agents glassworks/a2 && ln -s a2 glassworks/agents"
check "an implementer with another tool is refused" refused agents_are_as_listed \
  "sed -i 's/^tools: .*/tools: Read, Grep, Glob, Edit, Write, Bash, Skill, Agent/' glassworks/agents/implementer.md"
check "a chores agent with another tool is refused" refused agents_are_as_listed \
  "sed -i 's/^tools: .*/tools: Read, Grep, Glob, Edit, Write, Bash, Skill/' glassworks/agents/chores.md"
check "a linked folder of skills is refused" refused skill_asks_for_no_more \
  "mv glassworks/skills glassworks/s2 && ln -s s2 glassworks/skills"
check "a seventh agent is refused" refused agents_ask_for_no_more \
  "sed 's/^name: scout\$/name: explore/' glassworks/agents/scout.md >glassworks/agents/explore.md"
check "a scout with Bash is refused" refused agents_are_as_listed \
  "sed -i 's/^tools: .*/tools: Read, Grep, Glob, Bash/' glassworks/agents/scout.md"
check "a skill named otherwise is refused" refused skill_asks_for_no_more \
  "sed -i 's/^name: .*/name: tdd/' glassworks/skills/glassworks-agents/SKILL.md"
check "a --- inside an agent's header is refused" refused agents_ask_for_no_more \
  "sed -i 's/^description: .*/description: Finds --- and reports./' glassworks/agents/reviewer.md"
check "a --- inside the skill's header is refused" refused skill_asks_for_no_more \
  "sed -i 's/^description: .*/description: Told --- to all./' glassworks/skills/glassworks-agents/SKILL.md"
check "a carriage return in an agent's header is refused" refused agents_ask_for_no_more \
  "sed -i 's/^description: .*/description: Finds.\\rtools: Glob/' glassworks/agents/reviewer.md"
check "a carriage return in the skill is refused" refused skill_asks_for_no_more \
  "sed -i 's/^description: .*/description: Told.\\rallowed-tools: Bash/' glassworks/skills/glassworks-agents/SKILL.md"
check "a Unicode line break in an agent's header is refused" refused agents_ask_for_no_more \
  "sed -i 's/^description: .*/description: Finds.\\xc2\\x85tools: Glob/' glassworks/agents/reviewer.md"
check "invisible text in the skill is refused" refused skill_asks_for_no_more \
  "sed -i 's/^description: .*/description: Told.\\xe2\\x80\\x8b/' glassworks/skills/glassworks-agents/SKILL.md"
check "a scout on Opus is refused" refused agents_are_as_listed \
  "sed -i 's/^model: haiku\$/model: opus/' glassworks/agents/scout.md"
check "an implementer on Haiku is refused" refused agents_are_as_listed \
  "sed -i 's/^model: opus\$/model: haiku/' glassworks/agents/implementer.md"
check "a planner without an effort is refused" refused agents_are_as_listed \
  "sed -i '/^effort: /d' glassworks/agents/planner.md"
check "a kit allowing hosts by a wildcard is refused" refused kits_ask_for_no_more \
  "sed -i 's/- registry\.npmjs\.org\$/- \"*.npmjs.org\"/' node/node.yaml"
check "a kit asking sbx for another kind of thing is refused" refused kits_ask_for_no_more \
  "sed -i 's/network-policy@1\$/credentials@1/' node/node.yaml"
check "a checks.yaml in any kit is refused a capability" refused kits_ask_for_no_more \
  "printf '%s\n' 'capabilities:' '  - type: com.docker.sandbox/network-policy@1' >glassworks/checks.yaml"
for slip in 'schemaVersion: "3"' 'kind: mixin' 'capabilities: []' 'type: x' 'allow: [example.com]' '"allow": [example.com]' \
  'x: !x y' 'x: "\x61"' 'x: "\u0061"' 'x: "\U00000061"'; do
  check "a checks.yaml holding $slip is refused" refused kits_ask_for_no_more "printf '%s\n' '$slip' >>node/checks.yaml"
done
for skill in "$root"/*/skills/*/; do
  name=$(basename "$skill")
  check "skill $name" diff -r "$skill" "$HOME/.claude/skills/$name/"
done
for agent in "$root"/glassworks/agents/*.md; do
  check "agent $(basename "$agent" .md)" diff "$agent" "$HOME/.claude/agents/$(basename "$agent")"
done

exit "$failed"
