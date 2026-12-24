#!/bin/bash
# Prepare an unpublished GitHub release for the version in Info.plist. A person always publishes.
# Usage: bash Tools/draft-release.sh Folio.dmg COMMIT
# The download is the ordinary test build. Add the notarized Folio.dmg from Tools/distribution.sh
# by hand before publishing. From then on this script leaves the draft alone.
set -euo pipefail
cd "$(dirname "$0")/.."
image="${1:?Pass the disk image.}"
commit="${2:?Pass the commit it was built from.}"
repo="${GITHUB_REPOSITORY:?Set GITHUB_REPOSITORY to owner/name.}"

[[ -s "$image" ]] || { echo "$image is missing or empty." >&2; exit 1; }
version="$(sed -n 's:.*<key>CFBundleShortVersionString</key><string>\([0-9][0-9.]*\)</string>.*:\1:p' Info.plist)"
[[ -n "$version" ]] || { echo 'Info.plist has no version.' >&2; exit 1; }
notes="docs/release-notes/$version.md"
[[ -s "$notes" ]] || { echo "Write $notes before releasing Folio $version." >&2; exit 1; }
tag="v$version"
name="Folio-$version-not-notarized.dmg"

# An update can leave a draft without its tag, so look for the title too. Tagged first, then newest.
found="$(gh api "repos/$repo/releases?per_page=100" --jq "map(select(.tag_name == \"$tag\" or .name == \"Folio $version\")) | sort_by([.tag_name != \"$tag\", -.id]) | .[] | [.id, .draft, .target_commitish, ([.assets[].name | select(. != \"$name\")] | length)] | @tsv")"
if grep -q $'\tfalse\t' <<< "$found"; then echo "Folio $version is already published. Raise the version for the next release."; exit 0; fi
if grep -q $'\t[1-9][0-9]*$' <<< "$found"; then echo "A Folio $version draft has a download someone added, so it stays as it is."; exit 0; fi
if [[ $(wc -l <<< "$found") -gt 1 ]]; then echo "There is an extra Folio $version draft. Delete the older one on the releases page."; fi
IFS=$'\t' read -r id _ target _ <<< "$found" || true

if [[ -n "$id" ]]; then
    order="$(gh api "repos/$repo/compare/$target...$commit" --jq .status)"
    if [[ "$order" != ahead && "$order" != identical ]]; then echo "The Folio $version draft already has a newer build."; exit 0; fi
fi

stage="$(mktemp -d "${TMPDIR:-/tmp}/FolioDraft.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
cp "$image" "$stage/$name"
if [[ -z "$id" ]]; then
    gh release create "$tag" "$stage/$name" --repo "$repo" --draft --target "$commit" --title "Folio $version" --notes-file "$notes"
else
    # GitHub drops the tag from a draft unless every update names it again.
    gh api -X PATCH "repos/$repo/releases/$id" -f tag_name="$tag" -f target_commitish="$commit" -F draft=true --silent
    gh release upload "$tag" "$stage/$name" --repo "$repo" --clobber
fi
echo "The Folio $version draft is ready to review."
