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
# - the notary's login saved in the keychain under the profile "lepine-notary":
#       xcrun notarytool store-credentials lepine-notary
#   It asks for the Apple ID, an app-specific password (account.apple.com → Sign-In and Security)
#   and the team ID. No password is ever written in this script or the repository.

cd "$(dirname "$0")/.." || exit 1
set -e

tag=$1
[ -n "$tag" ] || { echo "Usage: scripts/make-release.sh <tag>, e.g. v1.0"; exit 1; }
git rev-parse --verify --quiet "refs/tags/$tag" >/dev/null || { echo "No tag $tag"; exit 1; }

profile=${NOTARY_PROFILE:-lepine-notary}
identity=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -n 1)
[ -n "$identity" ] || { echo "No Developer ID Application certificate in the keychain"; exit 1; }
xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1 ||
    { echo "No notary login saved as \"$profile\": run  xcrun notarytool store-credentials $profile"; exit 1; }

out=build/release
source="$out/$tag-source"
mkdir -p "$out"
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

zip="$out/Lepine-$tag.zip"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
result=$(xcrun notarytool submit "$zip" --keychain-profile "$profile" --wait --output-format plist)
submission=$(echo "$result" | plutil -extract id raw -)
status=$(echo "$result" | plutil -extract status raw -)
echo "Notary: $status (submission $submission)"
# Apple's report says why an upload was refused, and lists warnings on an accepted one.
xcrun notarytool log "$submission" --keychain-profile "$profile"
[ "$status" = "Accepted" ] || { echo "Not notarized: see the report above"; exit 1; }
xcrun stapler staple "$app"
spctl --assess --type execute --verbose=2 "$app"

# Zipped again, so the download carries the stapled approval.
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
echo "Made $zip"
