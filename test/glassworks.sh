#!/bin/sh
# Tests the glassworks kit, what the kits' files must hold together, and CI's
# workflow. Run it inside the sandbox that glassworks.sbxenv.yaml declares: see README.md.
. "$(dirname "$0")/lib.sh"

# kits_agree KIT KIT ARG...: the two kits, made for one sandbox, have the same
# default for each arg. NAME=OTHER_NAME is one the second kit names differently.
kits_agree() {
  one=$1 other=$2
  shift 2
  for arg; do
    value=$(arg "$one" "${arg%%=*}")
    # An arg that neither has would compare as equal.
    [ -n "$value" ] && [ "$value" = "$(arg "$other" "${arg#*=}")" ] || return 1
  done
}

# The two lists a build compares, to see that the snapshot changes no package of
# the image, have the installed packages alone: dpkg still knows a removed one
# that left its configuration files. Run on a made-up status of dpkg's.
debian_sh_lists_installed_packages_alone() {
  mkdir -p "$tmp/dpkg/info" "$tmp/dpkg/updates" || return 1
  for package in 'kept install ok installed' 'removed deinstall ok config-files'; do
    printf 'Package: %s\nStatus: %s\nArchitecture: all\nMaintainer: nobody\nVersion: 1.0\nDescription: made up\n\n' "${package%% *}" "${package#* }"
  done >"$tmp/dpkg/status"
  listed=$(DPKG_ADMINDIR="$tmp/dpkg" sh "$root/sql/debian.sh" installed) || return 1
  [ "$listed" = "kept 1.0" ] || { echo "$listed"; return 1; }
}

# Each rebuild of the image's says that it is Debian's version too. Run on a
# made-up status of dpkg's, which goes in and comes out a paragraph a package.
rebuilds_provide_debians_version() {
  cat >"$tmp/status" <<'END'
Package: rebuilt
Version: 1.2-3+dhi1
Description: made up

Package: rebuilt-as-update
Version: 1.2-3+deb13u0+dhi1
Description: made up

Package: providing
Version: 1.2-3+dhi1
Provides: other (= 4), another
Description: made up

Package: dirmngr
Version: 1.2-3+dhi1
Description: made up

Package: debians
Version: 1.2-3+deb13u1
Description: made up

END
  cat >"$tmp/expected" <<'END'
Package: rebuilt
Version: 1.2-3+dhi1
Provides: rebuilt (= 1.2-3)
Description: made up

Package: rebuilt-as-update
Version: 1.2-3+deb13u0+dhi1
Provides: rebuilt-as-update (= 1.2-3+deb13u0), rebuilt-as-update (= 1.2-3)
Description: made up

Package: providing
Version: 1.2-3+dhi1
Provides: providing (= 1.2-3), other (= 4), another
Description: made up

Package: dirmngr
Version: 1.2-3+dhi1
Description: made up

Package: debians
Version: 1.2-3+deb13u1
Description: made up

END
  sh "$root/sql/debian.sh" provides <"$tmp/status" >"$tmp/provided" && diff "$tmp/expected" "$tmp/provided"
}

# debian_sh_refuses MESSAGE CALL...: the script's call fails, and says that.
debian_sh_refuses() {
  message=$1
  shift
  ! sh "$root/sql/debian.sh" "$@" >"$tmp/said" 2>&1 || { echo "not refused: $message"; return 1; }
  cat "$tmp/said"
  grep -qxF -e "$message" "$tmp/said"
}

debian_sh_keeps_the_images_packages() {
  printf '%s\n' 'one 1.0' 'two 1.0' >"$tmp/image"
  printf '%s\n' 'new 1.0' 'one 1.0' 'two 1.0' >"$tmp/added"
  printf '%s\n' 'one 1.0' 'two 1.1' >"$tmp/changed"
  printf '%s\n' 'new 1.0' 'one 1.0' >"$tmp/gone"
  sh "$root/sql/debian.sh" unchanged "$tmp/image" "$tmp/added" || return 1
  for after in changed gone; do
    debian_sh_refuses "the snapshot changes packages of the image: two 1.0" unchanged "$tmp/image" "$tmp/$after" || return 1
  done
}

debian_sh_ships_what_a_program_needs() {
  cat >"$tmp/expected" <<'END'
/etc/alternatives/tool
/etc/machine-id.conf
/etc/passwd
/etc/tool/passwd-
/usr/bin/tool
/usr/share/docs/tool
/usr/share/tool/man/data
END
  {
    cat "$tmp/expected"
    printf '/usr/share/%s/tool\n' doc man info lintian bug locale
    printf '/etc/%s\n' machine-id .pwd.lock passwd- shadow- group- gshadow- subuid- subgid-
  } | sh "$root/sql/debian.sh" shipped >"$tmp/shipped" && diff "$tmp/expected" "$tmp/shipped"
}

# Each name is linked by a run of its own, as when xargs splits a long list.
debian_sh_keeps_a_second_name() {
  mkdir -p "$tmp/new" "$tmp/out" && echo x >"$tmp/new/one" && ln "$tmp/new/one" "$tmp/new/two" || return 1
  for file in one two; do
    echo "$tmp/new/$file" | sh "$root/sql/debian.sh" link "$tmp/out"
  done
  [ "$tmp/out$tmp/new/one" -ef "$tmp/out$tmp/new/two" ] || { echo "two files are shipped for one"; return 1; }
}

# The script also refuses a file with capabilities, which only root can give: no
# check here tries that.
debian_sh_refuses_unsafe_modes() {
  mkdir -p "$tmp/ship/folder" && echo x >"$tmp/ship/folder/file" && ln -s file "$tmp/ship/folder/link" || return 1
  while read -r mode path message; do
    chmod a-s,u=rwx,go=rx "$tmp/ship" "$tmp/ship/folder" && chmod 644 "$tmp/ship/folder/file" || return 1
    sh "$root/sql/debian.sh" safe "$tmp/ship" || return 1
    chmod "$mode" "$tmp/ship/$path" || return 1
    debian_sh_refuses "$message: $tmp/ship/$path" safe "$tmp/ship" || return 1
  done <<'END'
4755 folder/file a file or folder of the kit is setuid or setgid
2755 folder/file a file or folder of the kit is setuid or setgid
2755 folder a file or folder of the kit is setuid or setgid
646 folder/file others can write a file or folder of the kit
757 folder others can write a file or folder of the kit
END
}

# prepare and collect compare two lists: empty ones would show no change. With
# the second status, dpkg-query fails.
debian_sh_refuses_an_empty_list() {
  mkdir -p "$tmp/none/info" "$tmp/none/updates" || return 1
  for status in '' 'no status'; do
    printf '%s' "$status" >"$tmp/none/status"
    DPKG_ADMINDIR="$tmp/none" debian_sh_refuses "dpkg lists no installed package" installed || return 1
  done
}

# Reads the script's text: a build that would show it can't run in a test. No
# snapshot is called none, so copy stops at its first check here.
debian_sh_collects_with_its_checks() {
  SNAPSHOT=none debian_sh_refuses "apt didn't use the snapshot's list: debian_none_dists_trixie" copy kit || return 1
  for call in copy collect; do
    sed -n "/^$call() {\$/,/^}\$/p" "$root/sql/debian.sh" >"$tmp/$call.sh"
    cat "$tmp/$call.sh"
  done
  grep -qxF '  unchanged /tmp/image /tmp/after' "$tmp/copy.sh" &&
    grep -qxF '  files | comm -13 /tmp/had - | shipped >/tmp/added' "$tmp/copy.sh" &&
    grep -qxF '  link /out </tmp/added' "$tmp/copy.sh" &&
    printf '%s\n' 'collect() {' '  copy "$1"' '  safe /out' '}' | diff - "$tmp/collect.sh"
}

# Reads the dockerfiles' text, for the same reason. The sql kit's other stages
# install too, in another image. The playwright kit's libraries are installed by
# Playwright, which runs apt-get itself.
builds_go_through_debian_sh() {
  for kit in sql c image-tools playwright; do
    case $kit in
      playwright)
        printf '%s\n' 'sh /tmp/debian.sh prepare' '/tmp/node_modules/.bin/playwright install-deps' \
          'sh /tmp/debian.sh copy playwright' 'sh /tmp/debian.sh safe /out' 'sh /tmp/debian.sh safe /tmp/ms-playwright'
        ;;
      *) printf '%s\n' 'sh /tmp/debian.sh prepare' 'apt-get update' 'apt-get install' "sh /tmp/debian.sh collect $kit" ;;
    esac >"$tmp/expected"
    commands "$root/$kit/$kit.dockerfile" | awk '
      $1 == "FROM" { on = $2 ~ /^docker\.io\/sbx\/claude@/ }
      on && ($1 == "apt-get" || $1 ~ /\/playwright$/) { print $1, $2 }
      on && $1 == "sh" { $1 = $1; print }
    ' >"$tmp/calls"
    diff "$tmp/expected" "$tmp/calls" || { echo "$kit"; return 1; }
  done
}

# sbx builds a kit from its own folder, so each has its copy.
kits_share_debian_sh() {
  set -- "$root"/*/debian.sh
  for copy; do cmp "$1" "$copy" || return 1; done
}

# A sandbox is Debian: another distribution's files are for other libraries.
no_kit_names_ubuntu() {
  for kit in "$root"/*/; do
    [ "$(basename "$kit")" != test ] || continue
    grep -Rin ubuntu "$kit"
    # 1 is no match, and more an error.
    [ "$?" -eq 1 ] || return 1
  done
}

# What find can't look into, agent_cannot_write hasn't checked.
folder_the_agent_cannot_read_is_no_pass() {
  closed=$tmp/closed
  mkdir -p "$closed/inner" && chmod 555 "$closed" "$closed/inner" || return 1
  agent_cannot_write "$closed"
  readable=$?
  chmod 000 "$closed/inner"
  agent_cannot_write "$closed"
  unreadable=$?
  # Or the folder can't be removed.
  chmod -R u+rwx "$closed"
  [ "$readable" -eq 0 ] && [ "$unreadable" -ne 0 ]
}

# A kit allows hosts by name, and asks sbx for these four kinds of thing. This
# catches a slip: a pull request can change this script too, so a kit's YAML is
# still read in review.
kits_ask_for_no_more() {
  ! awk '
    function no() { print FILENAME ": " $0 }
    # Its globs need the * that a kit is refused, so it may hold nothing of a kit.
    FILENAME ~ /\/checks\.yaml$/ {
      if ($0 ~ /schemaVersion|kind|capabilities|type:|allow|!|\\[xuU]/) no()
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

skill_files() {
  cat <<'END'
diagnosing-bugs/LICENSE
diagnosing-bugs/SKILL.md
glassworks-agents/SKILL.md
tdd/LICENSE
tdd/SKILL.md
tdd/mocking.md
tdd/tests.md
END
}

# A skill's header can hold hooks or tools allowed without asking, and the agents'
# skill goes to the host with them.
skill_asks_for_no_more() {
  [ ! -L "$root/glassworks/skills" ] &&
    [ "$(cd "$root/glassworks/skills" && find . ! -type d | sed 's|^\./||' | LC_ALL=C sort)" = "$(skill_files)" ] || return 1
  # Not file, which plain_text sets.
  for entry in $(skill_files); do
    path=$root/glassworks/skills/$entry
    # A newline in a path can make one file read as two of the list.
    [ -f "$path" ] && [ ! -L "$path" ] && runs_no_command "$path" && plain_text "$path" || { echo "$entry"; return 1; }
    case $entry in */SKILL.md) names_and_describes_alone "$path" || return 1 ;; esac
  done
}

# names_and_describes_alone SKILL.md: its header holds its folder's name and a
# description, and no other key.
names_and_describes_alone() {
  ! awk -v name="name: $(basename "$(dirname "$1")")" '
    function no() { print FILENAME ": " $0 }
    NR == 1 { if ($0 != "---") no(); next }
    /^---$/ { exit }
    /---/ { no() }
    !/^(name|description): / { no() }
    /^name: / && $0 != name { no() }
    $0 == name { named = 1 }
    /^description: / { described = 1 }
    END { if (!named || !described) print FILENAME ": no name or no description" }
  ' "$1" | grep .
}

# sbx skips an optional entry that it can't provide, and makes the sandbox
# without it.
skill_is_required() {
  ! sed '/^ *#/d' "$root/glassworks/glassworks.yaml" | grep optional
}

# The kits aren't all tried in one sandbox, where a skill of another's name would
# show.
skills_have_one_kit() {
  ! for skill in "$root"/*/skills/*/; do basename "$skill"; done | sort | uniq -d | grep .
}

# Nor would an agent or a skill of glassworks' that another kit replaces.
only_glassworks_brings_its_agents_and_skills() {
  for kit in "$root"/*/; do
    case "$(basename "$kit")" in glassworks | test) continue ;; esac
    find "$kit" \( -name '*.dockerfile' -o -name '*.yaml' \) \
      -exec grep -HF -e .claude/agents -e glassworks-agents -e skills/tdd -e skills/diagnosing-bugs {} +
  done >"$tmp/named"
  ! grep . "$tmp/named"
}

agents_load_what_they_share() {
  for agent in "$root"/glassworks/agents/*.md; do
    header "$agent" | grep -qxF 'skills: [glassworks-agents]' || { basename "$agent"; return 1; }
  done
}

# take_step NAME: that step's script of CI's workflow, as $runner/step. $runner is
# a new folder, for the step to use as GitHub's RUNNER_TEMP.
take_step() {
  runner=$tmp/runner
  rm -rf "$runner" && mkdir "$runner" || return 1
  awk -v name="      - name: $1" '
    script && /[^ ]/ && !/^          / { exit }
    script { sub(/^          /, ""); print }
    /^      - / { on = $0 == name }
    on && /^        run: \|$/ { script = 1; next }
    on && sub(/^        run: /, "") { print; exit }
  ' "$root/.github/workflows/test.yml" >"$runner/step"
  [ -s "$runner/step" ] || { echo "no script of the step: $1"; return 1; }
}

# base_passes [BASE]: the step of CI's workflow that checks the base passes for a
# pull request into that branch, or for one with no base named.
base_passes() {
  take_step 'Check the base' || return 1
  env -u BASE_REF ${1+"BASE_REF=$1"} bash -e "$runner/step" >"$runner/log" 2>&1
}

# The log shows that the step ran, and refused the base.
another_base_fails() { ! base_passes release && says_the_base_isnt_main; }
no_base_fails() { ! base_passes '' && says_the_base_isnt_main && ! base_passes && says_the_base_isnt_main; }
says_the_base_isnt_main() { says "the pull request isn't into main"; }
# says TEXT: the log of the step that ran has this text. It shows if it doesn't.
says() { grep -qF "$1" "$runner/log" || { cat "$runner/log"; return 1; }; }

# kits_pass STEP: that step of CI's workflow passes on the kits.
kits_pass() {
  take_step "$1" || return 1
  (cd "$root" && bash -e "$runner/step") >"$runner/log" 2>&1 || { cat "$runner/log"; return 1; }
}

sandbox_files_pass() { kits_pass "Check each sandbox's file"; }
kit_files_pass() { kits_pass "Check each kit's files"; }

# sandbox_refused TEXT CHANGE: the step refuses the kits after this CHANGE, and its
# log has this text: a refusal for another reason would hide a missing one.
sandbox_refused() {
  runner=$tmp/runner
  refused sandbox_files_pass "$2" && says "$1"
}

# A sandbox named pair, of the node kit and of those that this adds.
pair="sed 's/kits-test-node/kits-test-pair/' test/node.sbxenv.yaml >test/pair.sbxenv.yaml && cp test/node.sh test/pair.sh"

sandbox_of_two_kits_passes() (
  copy_kits "$tmp/pair" && cd "$tmp/pair" &&
    sh -c "$pair && echo '  - source: ../bun' >>test/pair.sbxenv.yaml" && root=$tmp/pair && sandbox_files_pass
)

# The job sandbox alone signs in to Docker, and it waits for the job list, which
# checks the files. A sign-in is seen by these two spellings, in scripts too.
sandbox_files_are_checked_first() {
  own_lines '  list:' | grep -xF "      - name: Check each sandbox's file" &&
    own_lines '  sandbox:' | grep -xF '    needs: list' || return 1
  for text in 'sbx login' DOCKER_PAT; do
    awk -v text="$text" '/^(  )?[^ #]/ { job = $0 } index($0, text) { print job }' \
      "$root/.github/workflows/test.yml" | sort -u >"$tmp/held"
    echo '  sandbox:' | diff - "$tmp/held" || return 1
  done
}

# new_repository: an empty repository, as $tmp/repository, whose commits have a made-up
# identity.
new_repository() {
  rm -rf "$tmp/repository" && git init -q "$tmp/repository" &&
    git -C "$tmp/repository" config user.name test && git -C "$tmp/repository" config user.email test@example.invalid
}

# merge_passes MAIN BASE: the step of CI's workflow that checks the merge passes for
# a pull request merged into the commit BASE, with origin's main at MAIN, or missing
# if that is empty. The commits are main's first and second, and another branch's other.
merge_passes() {
  take_step 'Check the merge' || return 1
  new_repository || return 1
  (
    cd "$tmp/repository" || exit 1
    made_up first && made_up second -p first && made_up other -p first && made_up change -p first &&
      made_up merge -p "$2" -p change && git checkout -q --detach merge || exit 1
    [ -z "$1" ] || git update-ref refs/remotes/origin/main "$1" || exit 1
    bash -e "$runner/step"
  ) >"$runner/log" 2>&1
}

# checkout_passes CHANGE: the step of CI's workflow that refuses attributes and links
# passes in a repository that holds what the shell command CHANGE makes.
checkout_passes() {
  take_step 'Check for attributes and links' || return 1
  new_repository || return 1
  (cd "$tmp/repository" && sh -ec "$1" && git add . && bash -e "$runner/step") >"$runner/log" 2>&1
}

files_alone_pass() { checkout_passes 'mkdir test && echo x >test/file && echo x >file' || { cat "$runner/log"; return 1; }; }

# checkout_refused TEXT CHANGE: the step fails, and its log has this text.
checkout_refused() { ! checkout_passes "$2" && says "$1"; }

# The step after it already reads files that a link could stand for.
checkout_is_checked_first() {
  own_lines '  list:' | awk '
    /^      - name: Check for attributes and links$/ { first = 1 }
    /^      - name: Check each kit.s files$/ { exit }
    END { exit !first }
  '
}

# made_up NAME [-p PARENT]...: an empty commit, tagged with its name.
made_up() {
  name=$1
  shift
  commit=$(git commit-tree "$(git write-tree)" -m "$name" "$@") &&
    git update-ref "refs/tags/$name" "$commit"
}

merge_into_main_passes() { merge_passes first first; }
merge_without_main_fails() { ! merge_passes '' first && says "the merge isn't into main"; }
another_branchs_merge_fails() { ! merge_passes first other && says "the merge isn't into main"; }

# own_lines LINE: the job or step of CI's workflow that starts with this line,
# without its comments and scripts.
own_lines() {
  awk -v first="$1" '
    BEGIN { match(first, /[^ ]/); indent = RSTART }
    /^ *(#|$)/ { next }
    script && /^          / { next }
    { script = 0; match($0, /[^ ]/) }
    RSTART <= indent { on = $0 == first }
    on { print; script = /^        run:/ }
  ' "$root/.github/workflows/test.yml"
}

# The tests that run the step hold its script. This holds its other lines alone, not
# the job's: no condition, no failure forgiven, and the base that GitHub gives.
base_is_always_checked() {
  own_lines '      - name: Check the base' >"$tmp/held"
  diff - "$tmp/held" <<'END'
      - name: Check the base
        env:
          BASE_REF: ${{ github.base_ref }}
        run: |
END
}

# The tests that run its step hold the script.
required_check_always_looks_at_both_jobs() {
  own_lines '  tests-into-main:' >"$tmp/held"
  diff - "$tmp/held" <<'END'
  tests-into-main:
    needs: [list, sandbox]
    if: always()
    runs-on: ubuntu-24.04
    timeout-minutes: 20
    steps:
      - name: Every sandbox's tests passed
        env:
          LIST_RESULT: ${{ needs.list.result }}
          SANDBOXES_RESULT: ${{ needs.sandbox.result }}
        run: |
END
}

# own_lines sees one job or step: another could be skipped or forgiven too.
no_step_is_skipped_or_forgiven() {
  awk '
    /^ *#/ { next }
    /^  [^ ]/ || /^      - / { owner = $0 }
    /continue-on-error|defaults|(^|[^a-zA-Z_-])(if|shell)["\047 ]*:/ { print owner; print }
  ' "$root/.github/workflows/test.yml" >"$tmp/held"
  diff - "$tmp/held" <<'END'
      - name: Sign out of Docker
        if: always()
  tests-into-main:
    if: always()
END
}

# required_check_passes LIST SANDBOXES: the script of the required check passes when
# the two jobs had these results.
required_check_passes() {
  take_step "Every sandbox's tests passed" || return 1
  LIST_RESULT=$1 SANDBOXES_RESULT=$2 bash -e "$runner/step" >"$runner/log" 2>&1
}

required_check_needs_both_jobs() {
  required_check_passes success success || { cat "$runner/log"; return 1; }
  for result in failure cancelled skipped ""; do
    ! required_check_passes "$result" success || { echo "passes with the list: $result"; return 1; }
    ! required_check_passes success "$result" || { echo "passes with the sandboxes: $result"; return 1; }
  done
}

# choose_sandboxes FILE...: runs the step of CI's workflow that chooses the
# sandboxes, as GitHub does, for a pull request that changes these files.
choose_sandboxes() {
  take_step 'Choose the sandboxes' || return 1
  for changed; do printf '%s\n' "$changed"; done >"$runner/changed"
  (cd "$root" && RUNNER_TEMP="$runner" GITHUB_OUTPUT="$runner/output" bash -e "$runner/step") >"$runner/log"
}

# starts SANDBOXES FILE...: a pull request that changes these files starts these
# sandboxes, or every one, and no other.
starts() {
  wanted=$1 list=
  shift
  for file in "$root"/test/*.sbxenv.yaml; do
    sandbox=$(basename "$file" .sbxenv.yaml)
    case " $wanted " in " every one " | *" $sandbox "*) list="$list,\"$sandbox\"" ;; esac
  done
  choose_sandboxes "$@" && echo "sandboxes=[${list#,}]" | diff - "$runner/output"
}

no_change_starts_glassworks() { starts 'glassworks'; }
kit_starts_those_that_build_it() { starts 'erlang glassworks gleam sql' erlang/erlang.yaml; }
unknown_file_starts_every_one() { starts 'every one' LICENSE; }

log_says_why() {
  choose_sandboxes bun/README.md playwright/README.md playwright/playwright.yaml || return 1
  for line in 'starts glassworks: always' 'starts playwright: playwright/README.md' 'leaves node'; do
    grep -qxF "$line" "$runner/log" || { echo "not said: $line"; cat "$runner/log"; return 1; }
  done
}

# GitHub's runner obeys a ##[command] anywhere in a line, and a ::command:: after blanks.
log_gives_the_runner_no_command() { ! grep -E '##\[|^[[:space:]]*::' "$runner/log"; }

choice_gives_the_runner_no_command() {
  choose_sandboxes 'node/##[add-mask]node' && grep '^starts node: ' "$runner/log" && log_gives_the_runner_no_command
}

# Of two names, because bash's %q leaves the [ as it is in a text with a line end.
attributes_give_the_runner_no_command() {
  checkout_refused 'git holds a .gitattributes' \
    "mkdir -p 'a/##[warning]made up' b && touch 'a/##[warning]made up/.gitattributes' b/.gitattributes" &&
    log_gives_the_runner_no_command
}

links_give_the_runner_no_command() {
  checkout_refused 'git holds a link' "ln -s x '##[warning]made up' && ln -s x b" && log_gives_the_runner_no_command
}

sandbox_file_gives_the_runner_no_command() {
  for command in '##[warning]' '::warning::'; do
    sandbox_refused 'not a name for a sandbox' \
      "mv test/node.sbxenv.yaml \"\$(printf 'test/a\n${command}made up.sbxenv.yaml')\"" &&
      log_gives_the_runner_no_command || return 1
  done
}

kit_gives_the_runner_no_command() {
  runner=$tmp/runner
  for command in '##[warning]' '::warning::'; do
    refused kit_files_pass "mkdir \"\$(printf 'a\n${command}made up')\"" && says 'not a name for a kit' &&
      log_gives_the_runner_no_command || return 1
  done
}

# lists WANTED BEFORE CHANGE: the step of CI's workflow that lists the changed files
# lists the WANTED ones, one a line, for a pull request that makes this CHANGE to
# a repository that BEFORE made. Both are shell commands that stage what they do.
lists() (
  take_step 'List the changed files' || return 1
  new_repository && cd "$tmp/repository" || return 1
  for commands in "$2" "$3"; do
    sh -ec "$commands" && git commit -q --allow-empty -m made-up || return 1
  done
  RUNNER_TEMP=$runner bash -e "$runner/step" && printf '%s\n' "$1" | diff - "$runner/changed"
)

moved_file_is_listed_under_both_names() {
  lists 'bun/tool.sh
c/tool.sh' 'mkdir c && echo tool >c/tool.sh && git add c' 'mkdir bun && git mv c/tool.sh bun/tool.sh'
}

submodule_told_to_be_ignored_is_listed() {
  lists 'linked' '
    git config -f .gitmodules submodule.linked.path linked
    git config -f .gitmodules submodule.linked.url https://example.invalid/linked
    git config -f .gitmodules submodule.linked.ignore all
    git add .gitmodules
    git update-index --add --cacheinfo 160000,1111111111111111111111111111111111111111,linked
  ' 'git update-index --cacheinfo 160000,2222222222222222222222222222222222222222,linked'
}

file_named_head_is_listed() { lists 'HEAD' : 'echo x >HEAD && git add ./HEAD'; }

# CI chooses the sandboxes by the kits their files name, so a script that reads
# another kit wouldn't run when that one changes. What lib.sh reads of a kit, it
# reads for the script that calls it. This sees $root/KIT/ alone: not a kit named to
# one of lib.sh's functions, nor another path to one.
scripts_read_only_their_kits() {
  for script in "$root"/test/*.sh; do
    sandbox=$(basename "$script" .sh)
    case $sandbox in glassworks | lib) continue ;; esac
    kits=$(sed -n 's|^  - source: \.\./\([a-z0-9-]*\)$|\1|p' "$root/test/$sandbox.sbxenv.yaml") || return 1
    grep -oE '[$][{]?root[}]?"?/[^/" ]*' "$script" | sed 's|.*/||' >"$tmp/read"
    while read -r folder; do
      [ "$folder" = test ] || printf '%s\n' "$kits" | grep -qxF -e "$folder" || { echo "$script: $folder"; return 1; }
    done <"$tmp/read"
  done
}

# CI chooses the sandboxes by a changed file's path, which for a link isn't the
# file that its tests read.
no_file_is_a_link() {
  links=$(cd "$root" && find . -path ./.git -prune -o -type l -print) && [ -z "$links" ] || { echo "$links"; return 1; }
}

check "the image-tools and python-ml kits are made in the same image" kits_agree image-tools python-ml imageDigest
check "the playwright and image-tools kits are made in the same image, from the same snapshot" kits_agree playwright image-tools imageDigest snapshot
check "the sql and image-tools kits are made in the same image, from the same snapshot" kits_agree sql image-tools imageDigest snapshot
check "the c and image-tools kits are made in the same image, from the same snapshot" kits_agree c image-tools imageDigest snapshot
check "a kit's build sees a package of the image that is removed" debian_sh_lists_installed_packages_alone
check "the image's rebuilds provide Debian's versions, dirmngr apart, when a kit is built" rebuilds_provide_debians_version
check "a kit's build is refused if installing changes or removes a package of the image" debian_sh_keeps_the_images_packages
check "a kit ships no documentation, nor what installing leaves in /etc" debian_sh_ships_what_a_program_needs
check "two names of one file are still one file in what a kit ships" debian_sh_keeps_a_second_name
check "a kit with a setuid or setgid file, or one that others can write, is refused" debian_sh_refuses_unsafe_modes
check "a kit's build is refused if dpkg lists no installed package" debian_sh_refuses_an_empty_list
check "a kit's build compares the image's packages, and checks what it ships" debian_sh_collects_with_its_checks
check "a build that doesn't compare the image's packages is refused" refused debian_sh_collects_with_its_checks \
  "sed -i '/^  unchanged /d' sql/debian.sh"
check "a build that ships every new file is refused" refused debian_sh_collects_with_its_checks \
  "sed -i 's/ | shipped//' sql/debian.sh"
check "a build that doesn't end by checking what it ships is refused" refused debian_sh_collects_with_its_checks \
  "sed -i '/^  safe /d' sql/debian.sh"
check "the sql, c, image-tools and playwright kits' builds go through debian.sh" builds_go_through_debian_sh
check "a build that collects under another kit's name is refused" refused builds_go_through_debian_sh \
  "sed -i 's/debian.sh collect image-tools;/debian.sh collect sql;/' image-tools/image-tools.dockerfile"
check "a build that installs before it prepares is refused" refused builds_go_through_debian_sh \
  "sed -i -e '/debian.sh prepare;/{h;d}' -e '/apt-get install/G' c/c.dockerfile"
check "a build that changes what it copied and doesn't check it after is refused" refused builds_go_through_debian_sh \
  "sed -i '/debian.sh safe \/out;/d' playwright/playwright.dockerfile"
check "every kit's debian.sh is the same" kits_share_debian_sh
check "a kit whose debian.sh differs by a byte is refused" refused kits_share_debian_sh \
  "sed '1s/\$/ /' sql/debian.sh >node/debian.sh"
check "no kit names Ubuntu" no_kit_names_ubuntu
check "a kit made from an Ubuntu image is refused" refused no_kit_names_ubuntu \
  "sed -i 's/^FROM node:[^ ]*/FROM Ubuntu:26.04/' node/node.dockerfile"
check "the playwright kit is built on the node kit's Node.js" kits_agree node playwright version=nodeVersion digest=nodeDigest
check "a folder that the agent can't read doesn't pass as one it can't write in" folder_the_agent_cannot_read_is_no_pass
check "the kits allow hosts by name and ask sbx for no more" kits_ask_for_no_more
check "a kit allowing hosts by a wildcard is refused" refused kits_ask_for_no_more \
  "sed -i 's/- registry\.npmjs\.org\$/- \"*.npmjs.org\"/' node/node.yaml"
check "a kit asking sbx for another kind of thing is refused" refused kits_ask_for_no_more \
  "sed -i 's/network-policy@1\$/credentials@1/' node/node.yaml"
check "a checks.yaml in any kit is refused a capability" refused kits_ask_for_no_more \
  "printf '%s\n' 'capabilities:' '  - type: com.docker.sandbox/network-policy@1' >glassworks/checks.yaml"
for slip in 'schemaVersion: "3"' 'kind: mixin' 'capabilities: []' 'type: x' 'allow: [example.com]' '"allow": [example.com]' \
  'x: y --allow-z' 'x: !x y' 'x: "\x61"' 'x: "\u0061"' 'x: "\U00000061"'; do
  check "a checks.yaml holding $slip is refused" refused kits_ask_for_no_more "printf '%s\n' '$slip' >>node/checks.yaml"
done

check "a repository of files alone passes CI's first job" files_alone_pass
check "a .gitattributes at the root is refused" checkout_refused 'git holds a .gitattributes' "echo '* text' >.gitattributes"
check "a .gitattributes in a folder is refused" checkout_refused 'git holds a .gitattributes' \
  "mkdir -p test/inner && echo '* text' >test/inner/.gitattributes"
check "a link that git holds is refused" checkout_refused 'git holds a link' "mkdir kit && ln -s kit test"
check "attributes and links are refused before any file is checked" checkout_is_checked_first
check "a check for them in the sandboxes' own job is refused" refused checkout_is_checked_first \
  "sed -i 's/^      - name: Check for attributes and links\$/  other:\n    steps:\n&/' .github/workflows/test.yml"
check "each environment file passes CI's first job" sandbox_files_pass
check "an environment file of two kits, named after neither, passes" sandbox_of_two_kits_passes
check "an environment file of one kit, named after none, is refused" sandbox_refused 'no kit of its name, and fewer than two kits' \
  "$pair"
check "an environment file of one kit twice, named after none, is refused" sandbox_refused 'no kit of its name, and fewer than two kits' \
  "$pair && echo '  - source: ../node' >>test/pair.sbxenv.yaml"
check "an environment file whose name is no name for a sandbox is refused" sandbox_refused 'not a name for a sandbox' \
  "mv test/node.sbxenv.yaml 'test/a node.sbxenv.yaml'"
check "an environment file naming its sandbox again is refused" sandbox_refused 'more than its sandbox and its kits' \
  "echo '\"name\": kits-test-bun' >>test/node.sbxenv.yaml"
check "an environment file named after another's sandbox is refused" sandbox_refused 'more than its sandbox and its kits' \
  "sed -i 's/^name: .*/name: kits-test-bun/' test/node.sbxenv.yaml"
check "an environment file with lifecycle commands is refused" sandbox_refused 'more than its sandbox and its kits' \
  "echo 'lifecycle: {}' >>test/node.sbxenv.yaml"
check "an environment file with a key after a carriage return in a comment is refused" sandbox_refused 'not plain text' \
  "printf '# x\\rlifecycle: {}\\n' >>test/node.sbxenv.yaml"
check "an environment file giving a folder outside the copy is refused" sandbox_refused 'more than its sandbox and its kits' \
  "sed -i 's|^workspace: .*|workspace: ../..|' test/node.sbxenv.yaml"
check "an environment file without its own kit is refused" sandbox_refused 'without its own kit' \
  "sed -i 's|- source: ../node\$|- source: ../bun|' test/node.sbxenv.yaml"
check "an environment file with a kit that is no folder is refused" sandbox_refused 'no kit nothing' \
  "echo '  - source: ../nothing' >>test/node.sbxenv.yaml"
check "an environment file that is a link is refused" sandbox_refused 'a link' \
  "mv test/node.sbxenv.yaml test/node.yaml && ln -s node.yaml test/node.sbxenv.yaml"
check "an environment file whose script can't be executed is refused" sandbox_refused 'no script to run' \
  "chmod a-x test/node.sh"
check "the environment files are checked before a runner signs in to Docker" sandbox_files_are_checked_first
check "a check of the environment files in the sandboxes' own job is refused" refused sandbox_files_are_checked_first \
  "sed -i 's/^      - name: Check each kit.s files\$/  other:\n    steps:\n&/' .github/workflows/test.yml"
check "a first job that signs in to Docker is refused" refused sandbox_files_are_checked_first \
  "sed -i 's/^      - name: Check each kit.s files\$/      - run: sbx login\n&/' .github/workflows/test.yml"
check "a first job with a script that is given Docker's token is refused" refused sandbox_files_are_checked_first \
  "sed -i 's/^          found=\$/          echo \${{ secrets.DOCKER_PAT }}\n&/' .github/workflows/test.yml"
check "a third job that signs in to Docker is refused" refused sandbox_files_are_checked_first \
  "sed -i 's/^  tests-into-main:\$/  other:\n    steps:\n      - run: sbx login\n&/' .github/workflows/test.yml"
check "a third job that is given Docker's token is refused" refused sandbox_files_are_checked_first \
  "sed -i 's/^  tests-into-main:\$/  other:\n    env:\n      PAT: \${{ secrets.DOCKER_PAT }}\n&/' .github/workflows/test.yml"
check "a sandboxes' job that doesn't wait for the first is refused" refused sandbox_files_are_checked_first \
  "sed -i '/^    needs: list\$/d' .github/workflows/test.yml"

check "a script reads only the kits its sandbox has" scripts_read_only_their_kits
check "a script that reads a kit its sandbox lacks is refused" refused scripts_read_only_their_kits \
  "echo 'cat \"\$root/bun/bun.yaml\"' >>test/node.sh"
check "a script that reads such a kit by another spelling is refused" refused scripts_read_only_their_kits \
  "echo 'cat \"\${root}\"/bun/bun.yaml' >>test/node.sh"
check "no file of the repository is a symbolic link" no_file_is_a_link
check "a script that links to another kit's file is refused" refused no_file_is_a_link \
  "mv test/bun.sh c/bun.sh && ln -s ../c/bun.sh test/bun.sh"
check "a link at the root is refused" refused no_file_is_a_link "ln -s bun/bun.yaml linked"
check "a file moved to another kit is listed under both names" moved_file_is_listed_under_both_names
check "a list that follows renames is refused" refused moved_file_is_listed_under_both_names \
  "sed -i 's/ --no-renames//' .github/workflows/test.yml"
check "a submodule that .gitmodules says to ignore is listed" submodule_told_to_be_ignored_is_listed
check "a file named HEAD is listed" file_named_head_is_listed
check "a pull request into main passes" base_passes main
check "a pull request into another branch than main fails, and says why" another_base_fails
check "a pull request with no base named fails, and says why" no_base_fails
check "a step that lets another base through is refused" refused another_base_fails \
  "sed -i 's/ = main \]/ != ignored ]/' .github/workflows/test.yml"
check "a step that takes no base for main is refused" refused no_base_fails \
  "sed -i 's/{BASE_REF-}/{BASE_REF:-main}/' .github/workflows/test.yml"
check "the step that checks the base has no condition, and the base that GitHub gives" base_is_always_checked
check "a check of the base that never runs is refused" refused base_is_always_checked \
  "sed -i 's/^      - name: Check the base\$/&\n        if: false/' .github/workflows/test.yml"
check "a check of a base that the pull request's author names is refused" refused base_is_always_checked \
  "sed -i 's/github\.base_ref/github.head_ref/' .github/workflows/test.yml"
check "a merge into main's last commit passes" merge_into_main_passes
check "a merge into a commit that main has moved on from passes" merge_passes second first
check "a merge into another branch than main fails, and says why" another_branchs_merge_fails
check "a merge fails if main is missing, and says why" merge_without_main_fails
check "a step that looks for the merge itself in main is refused" refused merge_into_main_passes \
  "sed -i 's/ HEAD^1 refs/ HEAD refs/' .github/workflows/test.yml"
check "a step that lets another branch's merge through is refused" refused another_branchs_merge_fails \
  "sed -i 's/merge-base --is-ancestor/merge-base/' .github/workflows/test.yml"
check "a step that lets a merge through if main is missing is refused" refused merge_without_main_fails \
  "sed -i 's/git merge-base/! git rev-parse -q --verify refs\/remotes\/origin\/main || &/' .github/workflows/test.yml"
check "the required check is tests-into-main, which always runs and is given both jobs' results" required_check_always_looks_at_both_jobs
check "a required check named test, as in earlier workflows, is refused" refused required_check_always_looks_at_both_jobs \
  "sed -i 's/^  tests-into-main:/  test:/' .github/workflows/test.yml"
check "a required check that a failed job skips is refused" refused required_check_always_looks_at_both_jobs \
  "sed -i '/^    if: always()$/d' .github/workflows/test.yml"
check "the required check passes only if both jobs succeeded" required_check_needs_both_jobs
check "a required check that passes when the sandboxes were skipped is refused" refused required_check_needs_both_jobs \
  "sed -i 's/\[ \(.[$]SANDBOXES_RESULT.\) = success \]/[[ \1 = @(success|skipped) ]]/' .github/workflows/test.yml"
check "the workflow has no if: but two always(), no continue-on-error, no shell: and no defaults" no_step_is_skipped_or_forgiven
check "a list of the changed files that may fail is refused" refused no_step_is_skipped_or_forgiven \
  "sed -i 's/^      - name: List the changed files$/&\n        continue-on-error: true/' .github/workflows/test.yml"
check "a first job that never runs is refused" refused no_step_is_skipped_or_forgiven \
  "sed -i 's/^  list:$/&\n    if: false/' .github/workflows/test.yml"
check "a step whose shell doesn't run its script is refused" refused no_step_is_skipped_or_forgiven \
  "sed -i 's/^      - name: Check the merge$/&\n        shell: bash -n {0}/' .github/workflows/test.yml"
check "a workflow with defaults is refused" refused no_step_is_skipped_or_forgiven \
  "sed -i 's/^jobs:$/defaults:\n  run:\n    working-directory: test\n\n&/' .github/workflows/test.yml"
check "a file of a kit no other sandbox builds starts its own and glassworks" starts 'glassworks python-ml' python-ml/README.md
check "a file of the erlang kit starts the sandboxes that build it" kit_starts_those_that_build_it
check "a file of the node kit starts the sandboxes that build it" starts 'glassworks node playwright playwright-image-tools' node/node.dockerfile
check "a sandbox's script starts it and glassworks alone" starts 'glassworks node' test/node.sh
check "a sandbox's environment file starts it and glassworks alone" starts 'erlang glassworks' test/erlang.sbxenv.yaml
check "a file of the image-tools kit starts its own sandbox and the one it shares with playwright" starts \
  'glassworks image-tools playwright-image-tools' image-tools/policy.xml
check "files of two kits start the sandboxes of both" starts 'bun c glassworks sql' bun/bun.yaml c/README.md
check "test/lib.sh starts every sandbox" starts 'every one' test/lib.sh
check "a file of a project under test/ starts every sandbox" starts 'every one' test/numbers/package.json
check "a file at the root starts every sandbox" unknown_file_starts_every_one
check "a file under .github/ starts every sandbox" starts 'every one' .github/workflows/test.yml
check "a name that git quotes starts every sandbox" starts 'every one' '"node/caf\303\251.md"'
check "a file of a kit that is gone starts every sandbox" starts 'every one' gone/gone.yaml
check "an unknown file after a kit's starts every sandbox" starts 'every one' node/README.md LICENSE
check "no changed file starts the glassworks sandbox alone" no_change_starts_glassworks
check "the log says which sandboxes start, and why" log_says_why
check "a changed file's name gives the runner no command" choice_gives_the_runner_no_command
check "the name of a .gitattributes gives the runner no command" attributes_give_the_runner_no_command
check "a link's name gives the runner no command" links_give_the_runner_no_command
check "an environment file's name gives the runner no command" sandbox_file_gives_the_runner_no_command
check "a folder's name gives the runner no command" kit_gives_the_runner_no_command
check "a choice without the glassworks sandbox is refused" refused no_change_starts_glassworks \
  "sed -i 's/=(\[glassworks\]=always)\$//' .github/workflows/test.yml"
check "a choice of a kit's own sandbox alone is refused" refused kit_starts_those_that_build_it \
  "sed -i 's/for kit in .*; do\$/for kit in \$sandbox; do/' .github/workflows/test.yml"
check "a choice of nothing for an unknown file is refused" refused unknown_file_starts_every_one \
  "sed -i 's/-\$every}/-}/' .github/workflows/test.yml"

check "the agents ask for no more than their job" agents_ask_for_no_more
check "the kit's skills ask for no more than a name and a description" skill_asks_for_no_more
check "every agent has its model, effort and tools" agents_are_as_listed
check "every agent preloads the skill glassworks-agents" agents_load_what_they_share
check "no sandbox is made without the kit's skills" skill_is_required
check "an optional skill is refused" refused skill_is_required \
  "sed -i '/agent-skill@1\$/a\\    optional: true' glassworks/glassworks.yaml"
check "no two kits have a skill of the same name" skills_have_one_kit
check "a kit with a skill of another's name is refused" refused skills_have_one_kit \
  "mkdir -p node/skills && cp -R glassworks/skills/glassworks-agents node/skills/"
check "no other kit brings glassworks' agents or skills" only_glassworks_brings_its_agents_and_skills
check "a dockerfile of another kit replacing an agent is refused" refused only_glassworks_brings_its_agents_and_skills \
  "echo 'COPY scout.md /home/agent/.claude/agents/scout.md' >>node/node.dockerfile"
check "a linked dockerfile of another kit replacing an agent is refused" refused only_glassworks_brings_its_agents_and_skills \
  "mv node/node.dockerfile node/made && echo 'COPY scout.md /home/agent/.claude/agents/scout.md' >>node/made && ln -s made node/node.dockerfile"
check "a YAML of another kit naming the agents' skill is refused" refused only_glassworks_brings_its_agents_and_skills \
  "echo '# /opt/node/skills/glassworks-agents' >>node/node.yaml"
check "a dockerfile of another kit bringing the skill tdd is refused" refused only_glassworks_brings_its_agents_and_skills \
  "echo 'COPY text.md /opt/node/skills/tdd/SKILL.md' >>node/node.dockerfile"
check "a YAML of another kit declaring the skill diagnosing-bugs is refused" refused only_glassworks_brings_its_agents_and_skills \
  "echo '      path: /opt/node/skills/diagnosing-bugs' >>node/node.yaml"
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
check "a copied skill allowing tools is refused" refused skill_asks_for_no_more \
  "sed -i '2a allowed-tools: Bash' glassworks/skills/tdd/SKILL.md"
check "a skill without a name is refused" refused skill_asks_for_no_more \
  "sed -i '/^name: /d' glassworks/skills/tdd/SKILL.md"
check "a skill without a description is refused" refused skill_asks_for_no_more \
  "sed -i '/^description: /d' glassworks/skills/tdd/SKILL.md"
check "a copied skill running a command from its other file is refused" refused skill_asks_for_no_more \
  "echo '- !\`id\`' >>glassworks/skills/tdd/tests.md"
check "a copied skill with a linked file is refused" refused skill_asks_for_no_more \
  "mv glassworks/skills/tdd/mocking.md glassworks/mocking.md && ln -s ../../mocking.md glassworks/skills/tdd/mocking.md"
check "a copied skill named otherwise is refused" refused skill_asks_for_no_more \
  "sed -i 's/^name: .*/name: glassworks-agents/' glassworks/skills/tdd/SKILL.md"
check "invisible text in a copied skill's other file is refused" refused skill_asks_for_no_more \
  "printf '\\342\\200\\213' >>glassworks/skills/tdd/mocking.md"
check "a file whose path reads as two of the list is refused" refused skill_asks_for_no_more \
  "cd glassworks/skills/tdd && rm mocking.md tests.md && folder=\$(printf 'mocking.md\\ntdd') && mkdir \"\$folder\" && echo id >\"\$folder/tests.md\""
check "a linked folder of a copied skill is refused" refused skill_asks_for_no_more \
  "mv glassworks/skills/tdd glassworks/t2 && ln -s ../t2 glassworks/skills/tdd"
check "a fourth skill is refused" refused skill_asks_for_no_more \
  "mkdir glassworks/skills/explore && sed 's/^name: .*/name: explore/' glassworks/skills/tdd/SKILL.md >glassworks/skills/explore/SKILL.md"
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
for agent in "$root"/glassworks/agents/*.md; do
  check "agent $(basename "$agent" .md)" diff "$agent" "$HOME/.claude/agents/$(basename "$agent")"
done

exit "$failed"
