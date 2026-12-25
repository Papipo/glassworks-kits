#!/bin/bash
# Refuses files that the sandboxes' jobs must not get. Run it at the repository's root.
set -e

# refuse MESSAGE [PATH]: the runner obeys commands in the log, so the path is
# escaped. Its first line alone: %q leaves a ##[command] as it is in a text with a
# line end.
refuse() {
  local message="$1"
  [ $# = 1 ] || message+=": $(printf %q "${2%%$'\n'*}")"
  echo "$message" >&2
  exit 1
}

# By one, git could write the job sandbox other bytes than those checked here.
refuse_attributes() {
  attributes="$(git ls-files -- ':(glob)**/.gitattributes')"
  [ -z "$attributes" ] || refuse "git holds a .gitattributes" "$attributes"
}

# The checks below can't see that a folder such as test is a link.
refuse_links() {
  entries="$(git ls-files --stage)"
  links="$(sed -n 's/^120000 [^\t]*\t//p' <<< "$entries")"
  [ -z "$links" ] || refuse "git holds a link" "$links"
}

# Every folder but test is a kit. One without a file that its tests need fails
# here: no other job would notice.
refuse_incomplete_kits() {
  found=
  for folder in */; do
    kit="${folder%/}"
    [ "$kit" != test ] || continue
    case "$kit" in *[!a-z0-9-]*) refuse "a folder's name is not a name for a kit" ;; esac
    for file in "$kit/$kit.yaml" "test/$kit.sbxenv.yaml" "test/$kit.sh"; do
      [ -f "$file" ] || refuse "missing" "$file"
    done
    found=yes
  done
  [ -n "$found" ] || refuse "no kit"
}

# sbx runs the commands that an environment file can hold, on a runner that is
# signed in to Docker. So each is refused here if it holds more than it needs.
refuse_unexpected_environment_files() {
  for file in test/*.sbxenv.yaml; do
    sandbox="${file#test/}"
    sandbox="${sandbox%.sbxenv.yaml}"
    case "$sandbox" in *[!a-z0-9-]*) refuse "an environment file's name is not a name for a sandbox" ;; esac
    [ ! -L "$file" ] || refuse "a link" "$file"
    # Another byte, such as a carriage return, can end a line for sbx alone.
    [ "$(LC_ALL=C tr -d '\011\012\040-\176' < "$file" | wc -c)" = 0 ] || refuse "not plain text" "$file"
    kits="$(sed -n 's|^  - source: \.\./\([a-z0-9-]*\)$|\1|p' "$file")"
    {
      printf '%s\n' 'schemaVersion: "1"' "name: kits-test-$sandbox" 'agent: claude' 'workspace: ..' 'kits:'
      printf '  - source: ../%s\n' $kits
    } | cmp -s - <(sed '/^ *#/d' "$file") || refuse "more than its sandbox and its kits, or less" "$file"
    for kit in $kits; do
      [ -f "$kit/$kit.yaml" ] || refuse "no kit $kit" "$file"
    done
    if [ -d "$sandbox" ]; then
      grep -qxF -e "$sandbox" <<< "$kits" || refuse "without its own kit" "$file"
    else
      [ "$(sort -u <<< "$kits" | wc -l)" -ge 2 ] || refuse "no kit of its name, and fewer than two kits" "$file"
    fi
    [ -f "test/$sandbox.sh" ] && [ -x "test/$sandbox.sh" ] || refuse "no script to run" "$file"
  done
}

refuse_attributes
refuse_links
refuse_incomplete_kits
refuse_unexpected_environment_files
