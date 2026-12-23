#!/bin/bash
# Offline checks for Tools/draft-release.sh with a simulated GitHub. Nothing is created or sent.
set -uo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/FolioRelease.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/repo/Tools" "$tmp/repo/docs/release-notes"
cat > "$tmp/bin/gh" <<'STUB'
#!/bin/bash
echo "$*" >> "$LOG"
if [[ "$1" == api && "$2" == *"/releases?"* ]]; then jq -r "$4" <<< "$RELEASES"
elif [[ "$1" == api && "$2" == *"/compare/"* ]]; then echo "$ORDER"
fi
STUB
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH" LOG="$tmp/log" GITHUB_REPOSITORY=example/folio
cp Tools/draft-release.sh "$tmp/repo/Tools/" 2>/dev/null
echo '<key>CFBundleShortVersionString</key><string>9.1</string>' > "$tmp/repo/Info.plist"
echo 'Notes' > "$tmp/repo/docs/release-notes/9.1.md"
echo 'image' > "$tmp/repo/Folio.dmg"
misses=0
try() { # releases, order
    export RELEASES="$1" ORDER="${2:-ahead}"; : > "$LOG"
    out="$(bash "$tmp/repo/Tools/draft-release.sh" Folio.dmg newsha 2>&1)"; code=$?
    changes="$(grep -vE '^api repos/[^ ]*(releases\?|compare/)' "$LOG")"
}
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; echo "     got ($code): $out | $changes"; misses=$((misses+1)); fi; }
draft() { echo "[{\"id\":7,\"tag_name\":\"v9.1\",\"draft\":$1,\"target_commitish\":\"oldsha\",\"assets\":[$2]}]"; }
mine='{"name":"Folio-9.1-not-notarized.dmg"}'

try '[{"id":3,"tag_name":"v9.0","draft":false,"target_commitish":"x","assets":[]}]'
check 'A new version gets one draft with its notes, the exact commit and a clearly named download' \
  '[[ $code == 0 && $(wc -l <<< "$changes") -eq 1 && "$changes" == "release create v9.1 "*"Folio-9.1-not-notarized.dmg"* && "$changes" == *"--draft"* && "$changes" == *"--target newsha"* && "$changes" == *"docs/release-notes/9.1.md"* ]]'
try "$(draft true "$mine")"
check 'A newer build refreshes the draft and keeps edited notes' \
  '[[ $code == 0 && "$changes" == *"release upload v9.1 "*"--clobber"* && "$changes" == *"target_commitish=newsha"* && "$changes" == *"draft=true"* && "$changes" != *notes* && "$changes" != *create* ]]'
check 'A refresh names the version tag again, because GitHub drops a tag that is left out' '[[ "$changes" == *"tag_name=v9.1"* ]]'
try '[{"id":7,"tag_name":"untagged-abc","name":"Folio 9.1","draft":true,"target_commitish":"oldsha","assets":['"$mine"']}]'
check 'A draft that lost its tag is repaired before its download is replaced, never duplicated' \
  '[[ $code == 0 && "$changes" != *create* && "$(head -1 <<< "$changes")" == *"releases/7"*"tag_name=v9.1"* && "$(tail -1 <<< "$changes")" == "release upload v9.1 "* ]]'
entry() { echo "{\"id\":$1,\"tag_name\":\"$2\",\"name\":\"Folio 9.1\",\"draft\":$3,\"target_commitish\":\"oldsha\",\"assets\":[$4]}"; }
try "[$(entry 7 untagged-old true "$mine"),$(entry 5 v9.1 true "$mine")]"
check 'With two drafts, the tagged one is refreshed and the other is left alone' \
  '[[ $code == 0 && "$changes" == *"releases/5"* && "$changes" != *"releases/7"* && "$changes" != *create* && "$changes" != *elete* && "$out" == *"extra"* ]]'
try "[$(entry 5 untagged-old true "$mine"),$(entry 7 untagged-new true "$mine")]"
check 'With two untagged drafts, the newest one is repaired' \
  '[[ $code == 0 && "$(head -1 <<< "$changes")" == *"releases/7"*"tag_name=v9.1"* && "$changes" != *"releases/5"* && "$changes" != *create* ]]'
try "[$(entry 7 v9.1 true "$mine"),$(entry 5 untagged-old true "$mine,{\"name\":\"Folio.dmg\"}")]"
check 'A download someone added to either draft stops the refresh' '[[ $code == 0 && -z "$changes" ]]'
try "[$(entry 7 untagged-new true "$mine"),$(entry 5 untagged-old false "$mine")]"
check 'A version published from an untagged draft still counts as published' '[[ $code == 0 && -z "$changes" ]]'
try "$(draft true "$mine")" behind
check 'Rerunning an older build leaves a newer draft alone' '[[ $code == 0 && -z "$changes" ]]'
try "$(draft true "$mine,{\"name\":\"Folio.dmg\"}")"
check 'A draft holding a download someone added is left alone' '[[ $code == 0 && -z "$changes" ]]'
try "$(draft false "$mine")"
check 'A published release is never changed' '[[ $code == 0 && -z "$changes" ]]'
: > "$tmp/repo/Folio.dmg"; try '[]'
check 'An empty download stops the draft' '[[ $code != 0 && -z "$changes" && "$out" == *"missing or empty"* ]]'
echo 'image' > "$tmp/repo/Folio.dmg"; rm "$tmp/repo/docs/release-notes/9.1.md"; try '[]'
check 'A version without notes stops the draft' '[[ $code != 0 && -z "$changes" && "$out" == *"docs/release-notes/9.1.md"* ]]'

version="$(sed -n 's:.*<key>CFBundleShortVersionString</key><string>\([^<]*\)</string>.*:\1:p' "$root/Info.plist")"
notes="$root/docs/release-notes/$version.md"
check "Folio $version has release notes that name it and disclose the missing notarization" \
  '[[ -s "$notes" ]] && grep -qF "Folio $version" "$notes" && grep -qi "notarized" "$notes" && grep -q "Mac $version" "$root/Folio-Quick-Start.html"'
check 'No release step can publish' '[[ -f "$root/Tools/draft-release.sh" && -f "$root/.github/workflows/release.yml" ]] && ! grep -nE "draft=false|--draft=false|release edit" "$root/Tools/draft-release.sh" "$root/.github/workflows/release.yml"'
[[ $misses == 0 ]] || { echo "$misses release checks failed."; exit 1; }
echo 'Release checks passed.'
