#!/bin/sh
# Tests the gitleaks kit. Run it inside the sandbox that gitleaks.sbxenv.yaml
# declares: see README.md.
. "$(dirname "$0")/lib.sh"

# The clean scan comes first to show that the second fails for the token, and not
# because gitleaks can't run. The token is made up, and put together here so that
# no file of the repository holds it whole.
finds_a_staged_token() (
  git init -q "$tmp/repository" && cd "$tmp/repository" &&
    echo clean >file && git add file &&
    without_network gitleaks git --staged --redact --no-banner &&
    printf 'ghp_%s\n' zyxwvutsrqponmlkjihgfedcba9876543210 >file && git add file &&
    ! without_network gitleaks git --staged --redact --no-banner
)

check "gitleaks is the kit's" come_from /usr/local/bin gitleaks
check "gitleaks is the release the kit's YAML names" is_the_release_asked_for gitleaks
check "gitleaks finds a token in a staged file, with no network" finds_a_staged_token

exit "$failed"
