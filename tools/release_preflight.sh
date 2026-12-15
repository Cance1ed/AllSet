#!/usr/bin/env bash
# Run the same secret-free preflight locally or in a hosted Linux runner.
set -euo pipefail
expected_sha="${1-}"
expected_version="${2-}"
out="${3-}"
if [[ ! "$expected_sha" =~ ^[0-9a-f]{40}$ || ! "$expected_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || "$out" != /* ]]; then
    echo "Usage: release_preflight.sh FULL_SHA X.Y.Z /absolute/output" >&2
    exit 2
fi
git cat-file -e "${expected_sha}^{commit}"
git merge-base --is-ancestor "$expected_sha" HEAD
src="$(mktemp -d)"
trap 'rm -rf -- "$src"' EXIT
git archive "$expected_sha" | tar -xf - -C "$src"
mkdir -p -- "$out"
zip="$out/AllSet-$expected_version.zip"
test ! -e "$zip"
grep -qFx "## Version: $expected_version" "$src/AllSet.toc"
python3 "$src/tools/package_release.py" --output "$zip" | tee "$out/package-check.txt"
unzip -tq "$zip"
awk '/^# All Set / { if (++heading == 2) exit } { print }' "$src/CHANGELOG.md" > "$out/release-notes.md"
grep -Fx "# All Set $expected_version" "$out/release-notes.md" >/dev/null
sha="$(sha256sum "$zip" | cut -d ' ' -f 1)"
printf 'Commit: %s\nVersion: %s\nSHA256: %s\n' "$expected_sha" "$expected_version" "$sha" >"$out/manifest.txt"
if [[ -n "${GITHUB_STEP_SUMMARY-}" ]]; then
    {
        printf '### All Set dry run (no uploads)\n\n'
        cat "$out/manifest.txt"
        printf '\n- GitHub: Cance1ed/AllSet\n- CurseForge: project 1855608\n- NewBeeBox: project 44338, Forever 1.60.1\n'
    } >> "$GITHUB_STEP_SUMMARY"
fi
cat "$out/manifest.txt"
