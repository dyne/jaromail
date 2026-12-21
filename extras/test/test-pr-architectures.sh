#!/usr/bin/env zsh
source "${0:A:h}/lib/module_helpers.zsh"
command -v git >/dev/null || exit 77

selector="$repo_root/.github/scripts/pr-architectures.sh"
single='architectures=["x86_64"]'
both='architectures=["x86_64","arm64"]'
export GIT_CONFIG_GLOBAL=/dev/null
cd "$tmp_root"
git init -q
git config user.name Fixture
git config user.email fixture@example.invalid
mkdir -p src/filter src/zlibs docs .github/workflows
touch src/filter/helper.c
git add .
git commit -qm base
base=$(git rev-parse HEAD)

# Native changes on the target branch alone should not expand the PR matrix.
git switch -qc target
touch CMakeLists.txt
git add .
git commit -qm upstream
git switch -qc topic "$base"
touch src/zlibs/mutt docs/manual.md
git add .
git commit -qm scripts
assert_equal "$(bash "$selector" target HEAD)" "$single" "script and documentation changes"

git mv src/filter/helper.c docs/example.txt
git commit -qm rename
print update >> docs/manual.md
git commit -qam followup
assert_equal "$(bash "$selector" target HEAD)" "$both" "native removal earlier in the PR"

for item in src/filter/added.h cmake/toolchain.cmake build/release.py vendor/deps.lock .github/workflows/linux-static.yml; do
  mkdir -p "${item:h}"
  touch "$item"
  git add "$item"
  git commit -qm "$item"
  assert_equal "$(bash "$selector" HEAD^ HEAD)" "$both" "$item"
done
assert_equal "$(bash "$selector" missing HEAD 2>/dev/null)" "$both" "unavailable comparison"
