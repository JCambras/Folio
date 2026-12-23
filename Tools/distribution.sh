#!/bin/bash
set +x
set -euo pipefail
fail() { echo "$1" >&2; exit 1; }
[[ ${FOLIO_TEAM_ID:-} =~ ^[A-Z0-9]{10}$ ]] || fail 'Set FOLIO_TEAM_ID to the ten-character Apple team ID.'
case "${1:-}:$#" in
    --submit:1) [[ -n ${FOLIO_NOTARY_PROFILE:-} ]] || fail 'Set FOLIO_NOTARY_PROFILE to a notarytool Keychain profile name.' ;;
    --verify:2) ;;
    *) fail 'Usage: bash Tools/distribution.sh --submit | --verify /path/to/Folio.dmg' ;;
esac

requirement="anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = \"$FOLIO_TEAM_ID\""
check_signature() {
    codesign --verify --strict -R="$requirement" "$1" || fail 'Invalid Developer ID signature or wrong team.'
}

verify_image() (
    local disk="$1" mount app
    check_signature "$disk"
    hdiutil verify "$disk"
    xcrun stapler validate "$disk"
    spctl --assess --type open --context context:primary-signature --verbose=4 "$disk" ||
        fail 'Gatekeeper rejected the disk image.'
    mount="$(mktemp -d "${TMPDIR:-/tmp}/FolioMount.XXXXXXXX")"
    trap 'rmdir "$mount"' EXIT
    hdiutil attach -readonly -nobrowse -mountpoint "$mount" "$disk"
    trap 'hdiutil detach "$mount" && { [[ ! -d "$mount" ]] || rmdir "$mount"; }' EXIT
    app="$mount/Folio.app"
    check_signature "$app/Contents/MacOS/ffmpeg"
    codesign --verify --deep --strict "$app"
    codesign --verify --strict -R="$requirement and identifier \"com.cambras.folio.studio\"" "$app"
    spctl --assess --type execute --verbose=4 "$app" || fail 'Gatekeeper rejected Folio.app.'
    shasum -a 256 "$disk"
)

if [[ "$1" == --verify ]]; then
    verify_image "$2"
    exit
fi

identity="$(security find-identity -v -p codesigning 2>/dev/null |
    awk -v team="$FOLIO_TEAM_ID" '/"Developer ID Application: / && index($0, "(" team ")\"") {print $2}')" ||
    fail 'Unable to query Developer ID Application identities.'
[[ "$identity" =~ ^[a-fA-F0-9]{40}$ ]] || fail 'Expected one valid Developer ID Application identity for this team in Keychain.'
profile="$FOLIO_NOTARY_PROFILE"
unset FOLIO_NOTARY_PROFILE
xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1 ||
    fail 'Check the notarytool Keychain profile and Apple connectivity.'

cd "$(dirname "$0")/.."
mkdir -p build/distribution
stage="$(mktemp -d "$PWD/build/distribution/.stage.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
export FOLIO_BUILD="$stage"
app="$stage/Folio.app"
helper="$app/Contents/MacOS/ffmpeg"
image="$stage/Folio.dmg"
bash build.sh
for item in "$helper" "$app"; do
    codesign --force --timestamp --options runtime --sign "$identity" "$item"
    check_signature "$item"
done
"$app/Contents/MacOS/Folio" --verify
bash package.sh "$stage"
codesign --force --timestamp --sign "$identity" "$image"
check_signature "$image"
xcrun notarytool submit "$image" --keychain-profile "$profile" --wait --output-format json >"$stage/result.json" 2>/dev/null ||
    fail 'Submission failed. Check notarytool history before retrying.'
status="$(plutil -extract status raw -o - "$stage/result.json")" || fail 'Unreadable notarization status.'
[[ "$status" == Accepted ]] || fail 'Image not accepted. Review notarytool history and log privately.'
xcrun stapler staple "$image" || fail "Stapling failed."
verify_image "$image"
mv -f "$image" build/distribution/Folio.dmg
echo 'Verified build/distribution/Folio.dmg'
