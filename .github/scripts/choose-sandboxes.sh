#!/bin/bash
# choose-sandboxes.sh FILE: chooses the sandboxes that a pull request starts, by the
# changed files that FILE lists, one a line. Run it at the repository's root.
#
# The required check must not pass without the test that matters. So a changed file
# that isn't known to be some sandbox's starts every one.
set -e

every=
# By a sandbox's own file, or by a kit's folder: the sandboxes it starts.
declare -A starts
for file in test/*.sbxenv.yaml; do
  sandbox="${file#test/}"
  sandbox="${sandbox%.sbxenv.yaml}"
  every="$every $sandbox"
  starts["$file"]="$sandbox"
  starts["test/$sandbox.sh"]="$sandbox"
  for kit in $(sed -n 's|^  - source: \.\./\([a-z0-9-]*\)$|\1|p' "$file"); do
    starts["$kit/"]+=" $sandbox"
  done
done

# glassworks' test holds the checks across kits, which a file of any kit can break.
declare -A why=([glassworks]=always)
while IFS= read -r file; do
  key="$file"
  case "$file" in test/*) ;; */*) key="${file%%/*}/" ;; esac
  # The runner obeys a ##[command] anywhere in a line. %q escapes its [,
  # as git has already quoted a name with a control character.
  printf -v name %q "$file"
  for sandbox in ${starts["$key"]-$every}; do
    why["$sandbox"]="${why["$sandbox"]-$name}"
  done
done < "$1"

list=
for sandbox in $every; do
  if [ -n "${why["$sandbox"]-}" ]; then
    list="$list,\"$sandbox\""
    echo "starts $sandbox: ${why["$sandbox"]}"
  else
    echo "leaves $sandbox"
  fi
done
echo "sandboxes=[${list#,}]" >> "$GITHUB_OUTPUT"
