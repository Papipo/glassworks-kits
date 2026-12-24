#!/bin/sh
# Tests the image-tools kit. Run it inside the sandbox that
# image-tools.sbxenv.yaml declares: see README.md.
. "$(dirname "$0")/lib.sh"

# Layer 1 of a PSD is the first of its own: 0 is all of them, flattened.
reads_a_psd_layer() (
  mkdir "$tmp/psd" && cd "$tmp/psd" &&
    magick -size 8x8 xc:red -size 8x8 xc:blue t.psd &&
    [ "$(magick identify -format '%m ' t.psd)" = "PSD PSD " ] &&
    [ "$(magick 't.psd[1]' -format '%[pixel:p{0,0}]' info:)" = "srgb(0,0,255)" ]
)

# compare exits with 1 for images that differ, and with 2 when it can't tell.
compares_images() (
  mkdir "$tmp/compare" && cd "$tmp/compare" &&
    magick -size 8x8 xc:red red.png &&
    magick -size 8x8 xc:blue blue.png &&
    magick compare -metric AE red.png red.png null: || return 1
  magick compare -metric AE red.png blue.png null:
  [ $? -eq 1 ]
)

writes_a_webp() (
  mkdir "$tmp/webp" && cd "$tmp/webp" &&
    magick -size 8x8 xc:red -profile /usr/share/color/icc/ghostscript/srgb.icc red.png &&
    [ -n "$(magick identify -format '%[profile:icc]' red.png)" ] &&
    cwebp -quiet red.png -o red.webp &&
    webpinfo -quiet red.webp
)

# refuses_urls: it is magick that refuses them, not the sandbox's network. On
# Linux http and ftp have no decoder, so magick may give that as the reason.
refuses_urls() {
  for scheme in https http ftp; do
    ! magick "$scheme://example.com/a.png" "$tmp/url.png" 2>"$tmp/refusal" || return 1
    cat "$tmp/refusal"
    case "$scheme" in
      https) grep -q 'not allowed by the security policy' "$tmp/refusal" ;;
      *) grep -qE 'not allowed by the security policy|no decode delegate' "$tmp/refusal" ;;
    esac || return 1
  done
}

# Whether magick fails says nothing: after the refusal it draws the text as given.
refuses_a_file_as_a_caption() {
  echo "a file's text" >"$tmp/caption"
  magick "label:@$tmp/caption" "$tmp/caption.png" 2>"$tmp/refusal"
  cat "$tmp/refusal"
  grep -q 'not allowed by the security policy' "$tmp/refusal"
}

# magick_is_capped RESOURCE LIMIT: that is the limit it says it has.
magick_is_capped() {
  magick -list resource >"$tmp/resources" && cat "$tmp/resources" && grep -qE "^  $1: $2\$" "$tmp/resources"
}

ghostscript_is_not_here() {
  ! command -v gs &&
    [ -s /opt/image-tools/packages.txt ] &&
    ! grep '^ghostscript' /opt/image-tools/packages.txt
}

# The image's dpkg knows none of the packages the image-tools kit lists: the kit
# brings only what the image lacks. All of them are Debian's own: a package
# rebuilt for the hardened image has dhi in its version.
image_tools_are_debians() {
  list=/opt/image-tools/packages.txt
  for package in imagemagick webp libgs-common; do
    grep "^$package " "$list" || return 1
  done
  ! grep dhi "$list" || return 1
  cut -d' ' -f1 "$list" | while read -r package; do
    ! dpkg-query -W "$package" 2>/dev/null || return 1
  done
}

check "ImageMagick, by its IM6 names too, and the webp tools are in /usr/bin" come_from /usr/bin \
  magick convert identify montage compare composite mogrify cwebp dwebp gif2webp img2webp webpinfo webpmux
check "magick reads a layer of a PSD" reads_a_psd_layer
check "magick compares two images" compares_images
check "an image with Ghostscript's sRGB profile becomes a webp" writes_a_webp
check "magick refuses an input given as a URL" refuses_urls
check "magick refuses to read a file into a caption" refuses_a_file_as_a_caption
check "magick's width limit is 32000 pixels" magick_is_capped Width '32(000P|KP)'
check "magick's height limit is 32000 pixels" magick_is_capped Height '32(000P|KP)'
check "magick's area limit is 256 MP" magick_is_capped Area 256MP
check "magick's memory limit is 1 GiB" magick_is_capped Memory 1GiB
check "magick's map limit is 2 GiB" magick_is_capped Map 2GiB
check "magick's disk limit is 2 GiB" magick_is_capped Disk 2GiB
check "Ghostscript itself doesn't come with its profiles" ghostscript_is_not_here
check "the image-tools kit lists its packages, Debian's and none of the image's" image_tools_are_debians
check "the image-tools kit's README gives the size it adds" readme_gives_the_size image-tools

exit "$failed"
