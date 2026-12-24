# What the test scripts share. Each one sources it, then runs inside a sandbox.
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

# fresh_project NAME: a fresh copy of that project of test/, as the current folder.
fresh_project() {
  rm -rf "$tmp/project"
  mkdir "$tmp/project"
  cd "$root/test/$1" || exit 1
  for file in *; do
    [ "$file" = build ] || cp -R "$file" "$tmp/project"
  done
  cd "$tmp/project" || exit 1
}

# without_network COMMAND...: the command reaches no host. Its proxy is a port
# nothing listens at, and so is where rebar3 looks for hex.
without_network() {
  nowhere=http://127.0.0.1:9
  env http_proxy=$nowhere https_proxy=$nowhere HTTP_PROXY=$nowhere HTTPS_PROXY=$nowhere HEX_CDN=$nowhere "$@"
}
