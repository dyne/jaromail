#!/usr/bin/env bash
set -eu

# Compare from the merge base. Count both sides of renames and keep full
# coverage if Git cannot establish that the PR leaves native builds alone.
if git diff --quiet --no-renames "$1...$2" -- \
    '*.c' '*.h' '*.cc' '*.cpp' '*.hpp' '*.cxx' '*.hxx' '*.S' '*.s' '*.asm' \
    '*CMakeLists.txt' '*.cmake' '*Makefile' cmake/ build/ vendor/ src/sieve/ VERSION \
    'extras/test/*-smoke.*' .github/scripts/ \
    .github/workflows/{pr-tests,linux-static,release}.yml; then
    echo 'architectures=["x86_64"]'
else
    echo 'architectures=["x86_64","arm64"]'
fi
