#!/bin/sh
# Tests the compose kit. Run it inside the sandbox that compose.sbxenv.yaml
# declares: see README.md.
. "$(dirname "$0")/lib.sh"

# up also passes without a compose file, so the service itself is asked.
service_starts() {
  run_check compose up && docker compose exec -T service true
}

down_removes_the_service() {
  run_check compose down && left=$(docker compose ps --all --quiet) && [ -z "$left" ]
}

mkdir "$tmp/project" && cd "$tmp/project" || exit 1
check "up passes a project with no compose file" run_check compose up

cat >compose.yaml <<'END'
services:
  service:
    image: busybox:1.37.0@sha256:5b0da975d434fb4475a57a353c505122dffbe8b066b7414a3a4391e20bc41028
    command: sleep infinity
END
check "up pulls a service's image and starts it" service_starts
check "registry-1.docker.io is only read" is_only_read https://registry-1.docker.io/v2/
check "auth.docker.io is only read" is_only_read https://auth.docker.io/token
check "production.cloudfront.docker.com is only read" is_only_read https://production.cloudfront.docker.com/
check "down removes the service" down_removes_the_service

exit "$failed"
