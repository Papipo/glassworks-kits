#!/bin/sh
# Tests the kits. Run it inside a sandbox made from them: see README.md.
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

# An agent's header can also hold hooks, MCP servers or a permission mode, which
# run on the host where glassworks' bin/setup-user installs it. Every agent names
# its tools, as one that doesn't gets them all, and those that judge can't edit.
agents_ask_for_no_more() {
  [ -d "$root/glassworks/agents" ] && [ ! -L "$root/glassworks/agents" ] || return 1
  [ "$(cd "$root/glassworks/agents" && ls)" = "$(printf '%s.md\n' chores implementer planner reviewer scout security-reviewer)" ] || return 1
  find "$root/glassworks/agents" -mindepth 1 \( ! -type f -o ! -name '*.md' -o -name '.*' \) | grep . && return 1
  # As in a skill, where Claude runs such commands before reading the text.
  grep -F -e '!`' -e '```!' "$root"/glassworks/agents/*.md && return 1
  ! awk '
    function no() { print FILENAME ": " $0 }
    FNR == 1 { head = ($0 == "---"); tools = 0; named = 0; if (!head) no(); next }
    head && /^---$/ { head = 0; if (!tools || !named) print FILENAME ": no tools or no name"; next }
    !head { next }
    # A parser takes either of two lines for one key.
    { key = $0; sub(/:.*/, "", key); if (seen[FILENAME, key]++) no() }
    !/^(name|description|model|effort|tools): / && $0 != "skills: [glassworks-agents]" { no() }
    /^tools: / { tools = 1 }
    # The checks below go by file name, so the name must be the same.
    /^name: / { named = 1; base = FILENAME; sub(/.*\//, "", base); sub(/\.md$/, "", base); if ($0 != "name: " base) no() }
    /^tools: / && FILENAME ~ /\/(reviewer|security-reviewer|planner)\.md$/ && $0 != "tools: Read, Grep, Glob, Bash" { no() }
    /^tools: / && FILENAME ~ /\/scout\.md$/ && $0 != "tools: Read, Grep, Glob" { no() }
    /^tools: / && FILENAME ~ /\/implementer\.md$/ && $0 != "tools: Read, Grep, Glob, Edit, Write, Bash, Skill" { no() }
    /^tools: / && FILENAME ~ /\/chores\.md$/ && $0 != "tools: Read, Grep, Glob, Edit, Write, Bash" { no() }
  ' "$root"/glassworks/agents/*.md | grep .
}

# The agents' skill goes to the host with them, and a skill's header can hold
# hooks or tools allowed without asking: it holds a name and a description,
# and runs no command.
skill_asks_for_no_more() {
  [ ! -L "$root/glassworks/skills" ] &&
    [ "$(cd "$root/glassworks/skills" && find . ! -type d)" = ./glassworks-agents/SKILL.md ] &&
    [ ! -L "$root/glassworks/skills/glassworks-agents/SKILL.md" ] || return 1
  # Claude runs the commands a skill's text gives this way before reading it.
  grep -F -e '!`' -e '```!' "$root/glassworks/skills/glassworks-agents/SKILL.md" && return 1
  ! awk '
    function no() { print FILENAME ": " $0 }
    NR == 1 { if ($0 != "---") no(); next }
    /^---$/ { exit }
    !/^(name|description): / { no() }
    /^name: / && $0 != "name: glassworks-agents" { no() }
  ' "$root/glassworks/skills/glassworks-agents/SKILL.md" | grep .
}

# What every agent is told lives in one skill, which each preloads.
agents_load_what_they_share() {
  for agent in "$root"/glassworks/agents/*.md; do
    awk 'NR > 1 && /^---$/ { exit 1 } /^skills: \[glassworks-agents\]$/ { exit 0 }' "$agent" ||
      { basename "$agent"; return 1; }
  done
}

# Haiku is never for reviews.
reviewers_run_on_opus() {
  for agent in reviewer security-reviewer; do
    head="$(awk 'NR > 1 && /^---$/ { exit } { print }' "$root/glassworks/agents/$agent.md")"
    printf '%s\n' "$head" | grep -qx 'model: opus' &&
      printf '%s\n' "$head" | grep -qx 'effort: medium' || { echo "$agent"; return 1; }
  done
}

# refused CHECK CHANGE: CHECK passes on a copy of the glassworks kit and fails
# once the shell command CHANGE alters it, so a check weakened by mistake shows,
# and one that can't run doesn't count as refusing.
refused() {
  rm -rf "$tmp/copy"
  mkdir "$tmp/copy"
  cp -R "$root/glassworks" "$tmp/copy/"
  (root="$tmp/copy" && "$1") >/dev/null 2>&1 || return 1
  (cd "$tmp/copy" && sh -c "$2") || return 1
  ! (root="$tmp/copy" && "$1") >/dev/null 2>&1
}

fresh_project
check "gleam test passes" gleam test
check "rebar3 runs" rebar3 --version
check "gleam-cover, tests pass" covers 0

fresh_project
sed -i 's/== "positive"/== "negative"/' test/project_test.gleam
check "gleam-cover, a test fails" covers 1

fresh_project
printf '\npub fn negative_test() {\n  assert project.sign(-1) == "negative"\n}\n' >>test/project_test.gleam
printf '\npub fn zero_test() {\n  assert project.sign(0) == "positive"\n}\n' >>test/project_test.gleam
check "gleam-cover, two tests chosen" covers_the_chosen_tests

fresh_project
echo 'broken(' >>src/project.gleam
check "gleam-cover, the code doesn't compile" covers_nothing

check "the standards are a rule for Gleam files" rule_is_the_standards
check "the kits allow hosts by name and ask sbx for no more" kits_ask_for_no_more
check "the agents ask for no more than their job" agents_ask_for_no_more
check "the agents' skill asks for no more than a name and a description" skill_asks_for_no_more
check "the reviewers run on Opus" reviewers_run_on_opus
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
check "a reviewer on Opus only in its text is refused" refused reviewers_run_on_opus \
  "sed -i '/^model: opus\$/d' glassworks/agents/reviewer.md && echo 'model: opus' >>glassworks/agents/reviewer.md"
check "an agent running a command from a block is refused" refused agents_ask_for_no_more \
  "echo 'see \`\`\`!id\`\`\`' >>glassworks/agents/scout.md"
check "a skill with another file is refused" refused skill_asks_for_no_more \
  "echo id >glassworks/skills/glassworks-agents/run.sh"
check "an agent named other than its file is refused" refused agents_ask_for_no_more \
  "sed -i 's/^name: scout\$/name: reviewer/' glassworks/agents/scout.md"
check "an agent without tools is refused" refused agents_ask_for_no_more \
  "sed -i '/^tools: /d' glassworks/agents/chores.md"
check "a reviewer that can edit is refused" refused agents_ask_for_no_more \
  "sed -i 's/^tools: .*/tools: Read, Grep, Glob, Bash, Edit/' glassworks/agents/reviewer.md"
check "an agent preloading the skill only in its text is refused" refused agents_load_what_they_share \
  "sed -i '/^skills: /d' glassworks/agents/chores.md && echo 'skills: [glassworks-agents]' >>glassworks/agents/chores.md"
check "an agent with a key twice is refused" refused agents_ask_for_no_more \
  "sed -i 's/^model: opus\$/model: opus\\nmodel: haiku/' glassworks/agents/reviewer.md"
check "a linked folder of agents is refused" refused agents_ask_for_no_more \
  "mv glassworks/agents glassworks/a2 && ln -s a2 glassworks/agents"
check "an implementer with another tool is refused" refused agents_ask_for_no_more \
  "sed -i 's/^tools: .*/tools: Read, Grep, Glob, Edit, Write, Bash, Skill, Agent/' glassworks/agents/implementer.md"
check "a chores agent with another tool is refused" refused agents_ask_for_no_more \
  "sed -i 's/^tools: .*/tools: Read, Grep, Glob, Edit, Write, Bash, Skill/' glassworks/agents/chores.md"
check "a linked folder of skills is refused" refused skill_asks_for_no_more \
  "mv glassworks/skills glassworks/s2 && ln -s s2 glassworks/skills"
check "a seventh agent is refused" refused agents_ask_for_no_more \
  "sed 's/^name: scout\$/name: explore/' glassworks/agents/scout.md >glassworks/agents/explore.md"
check "a scout with Bash is refused" refused agents_ask_for_no_more \
  "sed -i 's/^tools: .*/tools: Read, Grep, Glob, Bash/' glassworks/agents/scout.md"
check "a skill named otherwise is refused" refused skill_asks_for_no_more \
  "sed -i 's/^name: .*/name: tdd/' glassworks/skills/glassworks-agents/SKILL.md"
check "a scout on Opus is refused" refused agents_are_as_listed \
  "sed -i 's/^model: haiku\$/model: opus/' glassworks/agents/scout.md"
check "an implementer on Haiku is refused" refused agents_are_as_listed \
  "sed -i 's/^model: opus\$/model: haiku/' glassworks/agents/implementer.md"
check "a planner without an effort is refused" refused agents_are_as_listed \
  "sed -i '/^effort: /d' glassworks/agents/planner.md"
for skill in "$root"/*/skills/*/; do
  name=$(basename "$skill")
  check "skill $name" diff -r "$skill" "$HOME/.claude/skills/$name/"
done
for agent in "$root"/glassworks/agents/*.md; do
  check "agent $(basename "$agent" .md)" diff "$agent" "$HOME/.claude/agents/$(basename "$agent")"
done

exit "$failed"
