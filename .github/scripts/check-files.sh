#!/bin/bash
# Refuses files that the sandboxes' jobs must not get. Run it at the repository's root.
set -e

refuse() {
  echo "$1" >&2
  exit 1
}

# By one, git could write the job sandbox other bytes than those checked here.
refuse_attributes() {
  attributes="$(git ls-files -- ':(glob)**/.gitattributes')"
  [ -z "$attributes" ] || refuse "git must hold no .gitattributes: git ls-files ':(glob)**/.gitattributes' finds it"
}

# The checks below can't see that a folder such as test is a link.
refuse_links() {
  entries="$(git ls-files --stage)"
  # 120000 is git's mode for a link.
  ! grep -q '^120000 ' <<< "$entries" || refuse "git must hold no link: git ls-files --stage | grep '^120000' finds it"
}

# Every folder but test is a kit. One without a file that its tests need fails
# here: no other job would notice.
refuse_incomplete_kits() {
  found=
  for folder in */; do
    kit="${folder%/}"
    [ "$kit" != test ] || continue
    case "$kit" in *[!a-z0-9-]*) refuse "a kit's folder may have only a-z, 0-9 and - in its name" ;; esac
    for file in "$kit/$kit.yaml" "test/$kit.sbxenv.yaml" "test/$kit.sh"; do
      [ -f "$file" ] || refuse "the kit $kit must have the file $file"
    done
    found=yes
  done
  [ -n "$found" ] || refuse "there must be a kit: a folder at the root"
}

# Another byte, such as a carriage return, can end a line for sbx only. A line of only
# a tab would end the list of hosts for the check below, and maybe not for sbx.
refuse_yaml_that_isnt_plain_text() {
  for file in */*.yaml; do
    [ "$(LC_ALL=C tr -d '\012\040-\176' < "$file" | wc -c)" = 0 ] || refuse "a YAML file may have only printable ASCII and line ends: $file"
  done
}

# This catches a slip, not a pull request made to get past it: a kit's YAML is still
# read in review. sbx env create --force approves whatever its YAML asks for,
# such as the Docker token, on a runner that is signed in to Docker.
refuse_kits_that_ask_for_more() {
  more="$(awk '
    function no() { print FILENAME ": " $0 }
    function indent() { match($0, /^ */); return RLENGTH }
    # With no methods, an entry allows any request, even one to another site of its CDN.
    function refuse_without_methods() {
      if (awaiting_methods) print awaiting_methods " (the next line must be methods: [GET, HEAD], aligned with hosts)"
      awaiting_methods = ""
    }
    # The methods of an entry are in its own file.
    FNR > 1 && awaiting_methods && indent() == methods_indent && /^ *methods: \[GET, HEAD\]$/ { awaiting_methods = ""; next }
    { refuse_without_methods() }
    # Its globs need the * that a kit is refused, so it may hold nothing of a kit.
    FILENAME ~ /\/checks\.yaml$/ && FILENAME != "checks/checks.yaml" {
      if ($0 ~ /schemaVersion|kind|capabilities|type|allow|!|\\[xuU]/) no()
      next
    }
    # The only path a kit may give: it narrows its entry.
    hosts && /^ *  paths: \[\/v2\/\*\*\]$/ { next }
    /[*!]|\\([xuU]|$)/ { no(); next }
    /type/ { hosts = 0; if ($0 !~ /^  - type: com\.docker\.sandbox\/(network-policy@2|agent-skills@1|agent-skill@1|agent-context@2)$/) no(); next }
    # Taken as a new list, it would end the one it is in early, and hide the hosts after it.
    hosts && indent() > allow_indent && /allow/ { no(); next }
    /allow/ { if ($0 !~ /^ *allow:$/) no(); hosts = 1; allow_indent = indent(); next }
    /^ *(#|$)/ { next }
    hosts && /^ *- hosts: \[[a-z0-9.-]+\]$/ { awaiting_methods = FILENAME ": " $0; methods_indent = indent() + 2; next }
    /hosts:|methods:|paths:/ { no(); next }
    hosts && (/^ *-/ || indent() > allow_indent) { no(); next }
    { hosts = 0 }
    END { refuse_without_methods() }
  ' */*.yaml)"
  [ -z "$more" ] || refuse "a kit may ask sbx only for hosts by name, for GET and HEAD only, skills and context: $more"
}

# sbx runs the commands that an environment file can hold, on a runner that is
# signed in to Docker. So each is refused here if it holds more than it needs.
refuse_unexpected_environment_files() {
  for file in test/*.sbxenv.yaml; do
    sandbox="${file#test/}"
    sandbox="${sandbox%.sbxenv.yaml}"
    case "$sandbox" in *[!a-z0-9-]*) refuse "an environment file's name may have only a-z, 0-9 and - before .sbxenv.yaml" ;; esac
    kits="$(sed -n 's|^  - source: \.\./\([a-z0-9-]*\)$|\1|p' "$file")"
    {
      printf '%s\n' 'schemaVersion: "1"' "name: kits-test-$sandbox" 'agent: claude' 'workspace: ..' 'kits:'
      printf '  - source: ../%s\n' $kits
    } | cmp -s - <(sed '/^ *#/d' "$file") || refuse "an environment file holds its sandbox's name and its kits, nothing else: $file"
    for kit in $kits; do
      [ -f "$kit/$kit.yaml" ] || refuse "the sandbox $sandbox names the kit $kit, which must have the file $kit/$kit.yaml"
    done
    if [ -d "$sandbox" ]; then
      grep -qxF -e "$sandbox" <<< "$kits" || refuse "the sandbox $sandbox must have the kit $sandbox"
    else
      [ "$(sort -u <<< "$kits" | wc -l)" -ge 2 ] || refuse "the sandbox $sandbox is named after no kit, so it must have two kits or more"
    fi
    [ -f "test/$sandbox.sh" ] && [ -x "test/$sandbox.sh" ] || refuse "the sandbox $sandbox must have a script that can be executed, test/$sandbox.sh"
  done
}

refuse_attributes
refuse_links
refuse_incomplete_kits
refuse_yaml_that_isnt_plain_text
refuse_kits_that_ask_for_more
refuse_unexpected_environment_files
