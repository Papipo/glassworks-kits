#!/bin/sh
# Tests the playwright kit. Run it inside the sandbox that
# playwright.sbxenv.yaml declares: see README.md.
. "$(dirname "$0")/lib.sh"

# The installer comes from the kit's own package.json and its lockfile, not from
# the arg, so the two are set together.
installer_is_of_the_release_asked_for() {
  grep -xF "    \"playwright\": \"$(arg playwright version)\"" "$root/playwright/package.json"
}

# npm ci checks a hash that the lockfile has, and takes a package without one:
# so every package there has its hash and comes from npm's registry, and the
# dockerfile runs npm in no other way, nor any package's own scripts.
installer_is_held_to_hashes() {
  node -e '
    const { packages } = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
    const entries = Object.entries(packages).filter(([path]) => path !== "");
    const bad = entries.filter(([, { integrity, resolved }]) =>
      !/^sha512-[A-Za-z0-9+/]{86}==$/.test(integrity) || !String(resolved).startsWith("https://registry.npmjs.org/"));
    for (const [path] of bad) console.log("no hash, or not from the registry: " + path);
    process.exit(bad.length > 0 || entries.length === 0 ? 1 : 0);
  ' "$root/playwright/package-lock.json" || return 1
  uses=$(commands "$root/playwright/playwright.dockerfile" | grep -wE 'npm|npx') || return 1
  ! printf '%s\n' "$uses" | grep -vxE ' *npm ci --ignore-scripts( --no-(fund|audit))*'
}

# The comparison the playwright kit's context asks for before the tests run, and
# the release the kit's YAML names.
project_browsers_and_kit_are_of_one_release() {
  release=$(arg playwright version) && [ -n "$release" ] &&
    npm ci &&
    [ "$(npx --no -- playwright --version)" = "Version $release" ] &&
    [ "$(cat /opt/playwright/playwright-version.txt)" = "$release" ]
}

# In the project that the check above installed. A browser that isn't in the kit
# can't be fetched.
tests_in_both_browsers() {
  run_check playwright e2e >"$tmp/tests" 2>&1 || { cat "$tmp/tests"; return 1; }
  cat "$tmp/tests"
  grep -qF '[chromium]' "$tmp/tests" &&
    grep -qF '[webkit]' "$tmp/tests" &&
    grep -q '^ *2 passed' "$tmp/tests" &&
    [ -s test-results/report.json ]
}

# The project's Playwright is made up, and leaves a file when asked for anything
# but its release.
e2e_refuses_another_release() (
  project_with_a_program || return 1
  printf '%s\n' '#!/bin/sh' "[ \"\$*\" = --version ] || { touch '$PWD/asked'; exit; }" 'echo "Version 0.0.1"' >node_modules/.bin/playwright
  chmod +x node_modules/.bin/playwright
  ! run_check playwright e2e >said 2>&1 || { echo "it passed"; return 1; }
  cat said
  grep -qF 0.0.1 said &&
    grep -qF "$(arg playwright version)" said &&
    ! grep -F 'playwright install' said &&
    [ ! -e asked ]
)

# Playwright names a browser's folder after it and its build's number. The full
# Chromium's is chromium-NUMBER.
brings_only_the_shell_of_chromium() {
  ls /opt/ms-playwright &&
    ls -d /opt/ms-playwright/chromium_headless_shell-* /opt/ms-playwright/webkit-* &&
    ! ls -d /opt/ms-playwright/chromium-*
}

# Debian gives it to a group that apt makes and the sandbox lacks, and makes it
# setuid.
launch_helper_is_plain() {
  find /usr -name dbus-daemon-launch-helper -ls | grep . &&
    ! find /usr -name dbus-daemon-launch-helper \( ! -uid 0 -o ! -gid 0 -o -perm /6000 \) | grep .
}

# getcap succeeds for a file it can't read too, and says so.
ptp_helper_has_no_capabilities() {
  helper=$(find /usr -name gst-ptp-helper) && [ -n "$helper" ] || { echo "no gst-ptp-helper"; return 1; }
  capabilities=$(/usr/sbin/getcap "$helper" 2>&1)
  [ -z "$capabilities" ] || { echo "$capabilities"; return 1; }
}

check "the playwright kit's package.json has the installer of the release its YAML names" installer_is_of_the_release_asked_for
fresh_project browsers
check "a project's Playwright, the kit's browsers and its YAML's version are of one release" project_browsers_and_kit_are_of_one_release
check "a project's tests run in Chromium and in WebKit, with no download" tests_in_both_browsers
check "the e2e check refuses a project of another Playwright release, and starts no test" e2e_refuses_another_release
check "the playwright kit brings Chromium's headless shell and WebKit, and no full Chromium" brings_only_the_shell_of_chromium
check "the agent can write nothing in /opt/ms-playwright and /opt/playwright" agent_cannot_write /opt/ms-playwright /opt/playwright
check "D-Bus's launch helper is root's, and neither setuid nor setgid" launch_helper_is_plain
check "GStreamer's PTP helper has no capabilities" ptp_helper_has_no_capabilities
# No sandbox has this kit and image-tools, so the policy of one replacing the
# other's wouldn't show.
check "the playwright kit brings no policy of ImageMagick's" [ ! -e /etc/ImageMagick-7 ]
check "the playwright kit lists its packages, Debian's and none of the image's" packages_are_debians playwright libnss3 libgles2
check "the playwright kit's README gives the size it adds" readme_gives_the_size playwright
check "the playwright kit's installer is held to hashes, and runs no package's scripts" installer_is_held_to_hashes
check "a package of the installer without a hash is refused" refused installer_is_held_to_hashes \
  "sed -i '/\"node_modules\/playwright-core\"/,/}/{/\"integrity\"/d}' playwright/package-lock.json"
check "a package of the installer from elsewhere is refused" refused installer_is_held_to_hashes \
  "sed -i 's#https://registry\.npmjs\.org/playwright-core/#https://example.com/playwright-core/#' playwright/package-lock.json"
check "an install that runs packages' scripts is refused" refused installer_is_held_to_hashes \
  "sed -i '/^ *#/!s/ --ignore-scripts//' playwright/playwright.dockerfile"

exit "$failed"
