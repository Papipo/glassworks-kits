#!/bin/sh
# Tests the c kit. Run it inside the sandbox that c.sbxenv.yaml declares: see
# README.md.
. "$(dirname "$0")/lib.sh"

# cc compiles a program that uses the C library's headers, and the program runs.
compiles_c() {
  mkdir -p "$tmp/c" &&
    printf '%s\n' '#include <stdio.h>' 'int main(void) { puts("made by cc"); return 0; }' >"$tmp/c/hello.c" &&
    cc -o "$tmp/c/hello" "$tmp/c/hello.c" &&
    [ "$("$tmp/c/hello")" = "made by cc" ]
}

check "cc compiles a C program, which runs" compiles_c
check "the c kit lists its packages, Debian's and none of the image's" packages_are_debians c gcc libc6-dev
check "the c kit's README gives the size it adds" readme_gives_the_size c

exit "$failed"
