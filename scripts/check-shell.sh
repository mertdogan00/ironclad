#!/usr/bin/env bash
# check-shell [root]: bash -n and shellcheck (style, --norc, no exclusions) on every script; each sha256 README.md
# prints on a line naming check.sh must equal check.sh's. Failures on stdout, one a line; exit 0 pass, 1 fail, 2 error.
set -uo pipefail

die() { echo "check-shell: $1" >&2; exit 2; }

root="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
[[ -d "$root" ]] || die "no such tree: $root"
cd "$root" || die "cannot enter $root"

for tool in find grep sha256sum shellcheck; do
  command -v "$tool" >/dev/null || die "$tool is not installed"
done
version=$(shellcheck --version | sed -n 's/^version: //p')
[[ -n "$version" ]] || die "shellcheck gave no version"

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

[[ -f check.sh && -f README.md ]] || { fail "check.sh or README.md is missing"; exit 1; }
actual=$(sha256sum check.sh | cut -d' ' -f1)
# why: only a sum on a line naming check.sh is its sum, so a future init.sh sum never trips this; any case is read,
# so a stale uppercase copy is caught too.
mapfile -t printed < <(grep -i 'check\.sh' README.md | grep -oiE '\b[0-9a-f]{64}\b' | sort -u)
(( ${#printed[@]} > 0 )) || fail "README.md prints no sha256 for check.sh (it is $actual)"
for sum in "${printed[@]}"; do
  [[ "$sum" == "$actual" ]] || fail "README.md prints sha256 $sum for check.sh but check.sh is $actual"
done

(( failures == 0 ))
