#!/bin/sh
# Make a notarized, downloadable Lepine.app from a tagged version, for a GitHub Release.
#
#   scripts/make-release.sh v1.0      makes build/release/Lepine-v1.0.zip
#
# Why: scripts/make-app.sh signs ad hoc, for this Mac only, so on any other Mac macOS refuses to
# open it. Signed with a Developer ID and notarized (checked by Apple's notary service), it opens
# anywhere, offline too, because Apple's approval is stapled to the app.
#
# Steps: a scratch checkout of the tag (a git worktree in build/release/), that tag's own
# scripts/make-app.sh, then a re-sign with the Developer ID and the hardened runtime (which
# notarization requires), the notary's check, stapling, a check that macOS accepts the result, and
# the zip. The scratch checkout is removed at the end.
#
# Needs, once per Mac:
# - a "Developer ID Application" certificate in the login keychain (Xcode → Settings → Accounts);
# - the notary's login saved in the keychain under the profile "lepine-notary" (or the name in
#   $NOTARY_PROFILE), best from an App Store Connect API key (a Team Key, Developer role):
#       xcrun notarytool store-credentials lepine-notary --key AuthKey_<id>.p8 --key-id <id> --issuer <issuer>
#   Run without flags, it asks instead (an Apple ID with an app-specific password also works).
#   No key or password is ever written in this script or the repository.
# $IDENTITY picks the signing certificate when the keychain holds more than one Developer ID.

cd "$(dirname "$0")/.." || exit 1
set -e

tag=$1
[ -n "$tag" ] || { echo "Usage: scripts/make-release.sh <tag>, e.g. v1.0"; exit 1; }
git rev-parse --verify --quiet "refs/tags/$tag" >/dev/null || { echo "No tag $tag"; exit 1; }

profile=${NOTARY_PROFILE:-lepine-notary}
if [ -z "$IDENTITY" ]; then
    identities=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | sort -u)
    [ -n "$identities" ] || { echo "No Developer ID Application certificate in the keychain"; exit 1; }
    [ "$(echo "$identities" | wc -l)" -eq 1 ] ||
        { echo "Several Developer ID certificates: set IDENTITY to one of"; echo "$identities"; exit 1; }
    IDENTITY=$identities
fi
identity=$IDENTITY
xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1 ||
    { echo "No notary login saved as \"$profile\" (or Apple's service is unreachable): see the header"; exit 1; }

out=build/release
source="$out/$tag-source"
mkdir -p "$out"
git worktree prune
git worktree remove --force "$source" 2>/dev/null || rm -rf "$source"
git worktree add --detach "$source" "$tag"
trap 'git worktree remove --force "$source" 2>/dev/null' EXIT

"$source/scripts/make-app.sh"
app="$source/build/Lepine.app"

# Inside out: the renderer's resource bundle, then the app, which seals everything in it.
for nested in "$app"/Contents/Resources/*.bundle; do
    codesign --force --timestamp --sign "$identity" "$nested"
done
codesign --force --timestamp --options runtime --sign "$identity" "$app"
codesign --verify --strict --deep "$app"

# The upload has its own name, so a refused or interrupted run never leaves an un-notarized zip
# under the release's name.
zip="$out/Lepine-$tag.zip"
upload="$out/upload-$tag.zip"
rm -f "$zip" "$upload"
ditto -c -k --keepParent "$app" "$upload"
result=$(xcrun notarytool submit "$upload" --keychain-profile "$profile" --wait --output-format plist) || true
rm -f "$upload"
submission=$(echo "$result" | plutil -extract id raw - 2>/dev/null) ||
    { echo "The upload failed:"; echo "$result"; exit 1; }
status=$(echo "$result" | plutil -extract status raw - 2>/dev/null) || status=unknown
echo "Notary: $status (submission $submission)"
# Apple's report says why an upload was refused, and lists warnings on an accepted one.
xcrun notarytool log "$submission" --keychain-profile "$profile" || true
[ "$status" = "Accepted" ] || { echo "Not notarized: see the report above"; exit 1; }
xcrun stapler staple "$app"
spctl --assess --type execute --verbose=2 "$app"

# Zipped only now, so the download carries the stapled approval.
ditto -c -k --keepParent "$app" "$zip"
echo "Made $zip"
