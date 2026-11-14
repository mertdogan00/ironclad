#!/usr/bin/env bash
# ironclad check-shell: init.sh and check.sh are piped into `sudo bash`, so no push may carry a script that fails
# bash -n or shellcheck (style level, --norc: no exclusions, waivers live beside their line), or a check.sh whose
# sha256 differs from README.md's. Input: [root], default this repo. Needs find, sha256sum, shellcheck.
# Output: one line per failure on stdout; the shellcheck version on stderr. Exits: 0 pass, 1 failures, 2 no tool.
set -uo pipefail

root="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
[[ -d "$root" ]] || { echo "check-shell: no such tree: $root"; exit 2; }
cd "$root" || exit 2

for tool in find sha256sum shellcheck; do
  command -v "$tool" >/dev/null || { echo "check-shell: $tool is not installed"; exit 2; }
done
version=$(shellcheck --version | sed -n 's/^version: //p')
[[ -n "$version" ]] || { echo "check-shell: shellcheck gave no version"; exit 2; }

mapfile -t scripts < <(find . -path ./.git -prune -o -type f -name '*.sh' -print | sort)
[[ -d .githooks ]] && mapfile -t -O "${#scripts[@]}" scripts < <(find .githooks -type f | sort)
echo "check-shell: shellcheck $version, ${#scripts[@]} scripts" >&2

failures=0
fail() { echo "$1"; failures=$((failures + 1)); }

for f in "${scripts[@]}"; do
  err=$(bash -n "$f" 2>&1) || fail "bash -n ${f#./}: ${err%%$'\n'*}"
done

while IFS= read -r line; do
  [[ -n "$line" ]] && fail "shellcheck ${line#./}"
done < <(shellcheck --norc -S style -f gcc "${scripts[@]}" 2>&1)

if [[ -f check.sh && -f README.md ]]; then
  actual=$(sha256sum check.sh | cut -d' ' -f1)
  mapfile -t printed < <(grep -oE '\b[0-9a-f]{64}\b' README.md | sort -u)
  if (( ${#printed[@]} == 0 )); then
    fail "README.md prints no sha256 for check.sh (it is $actual)"
  fi
  for sum in "${printed[@]}"; do
    [[ "$sum" == "$actual" ]] || fail "README.md prints sha256 $sum but check.sh is $actual"
  done
else
  fail "check.sh or README.md is missing"
fi

(( failures == 0 ))
