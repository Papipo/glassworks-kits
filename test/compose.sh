#!/bin/sh
# Tests the compose kit. Run it inside the sandbox that compose.sbxenv.yaml
# declares: see README.md.
. "$(dirname "$0")/lib.sh"

service_starts() {
  run_check compose up && docker compose exec -T service true
}

mkdir "$tmp/project" && cd "$tmp/project" || exit 1
cat >compose.yaml <<'END'
services:
  service:
    image: busybox:1.37.0@sha256:5b0da975d434fb4475a57a353c505122dffbe8b066b7414a3a4391e20bc41028
    command: sleep infinity
END
check "up pulls a service's image and starts it" service_starts

exit "$failed"
