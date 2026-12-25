#!/bin/sh
# Tests what the playwright and image-tools kits can break for each other. Run it
# inside the sandbox that playwright-image-tools.sbxenv.yaml declares: see README.md.
. "$(dirname "$0")/lib.sh"

check "magick writes, reads and compares PNGs beside the playwright kit" compares_images
check "magick refuses an input given as a URL beside the playwright kit" refuses_urls
check "ImageMagick's policy is the image-tools kit's" diff "$root/image-tools/policy.xml" /etc/ImageMagick-7/policy.xml
fresh_project browsers
check "a project's packages install" npm ci
check "a project's tests run in Chromium and in WebKit beside the image-tools kit, with no download" tests_in_both_browsers

exit "$failed"
