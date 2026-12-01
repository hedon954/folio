#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/xcodebuild.sh universal
app=$(./scripts/xcodebuild.sh universal --app-path)
./scripts/verify-universal.sh "$app"
name=$(basename "$app" .app)
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
if [[ -n ${RELEASE_TAG:-} && $RELEASE_TAG != "v$version" ]]; then
  echo "Tag $RELEASE_TAG does not match built version v$version" >&2
  exit 1
fi
mkdir -p build/release
stage=$(mktemp -d "$PWD/build/release/.dmg.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/root"
ditto "$app" "$stage/root/$name.app"
ln -s /Applications "$stage/root/Applications"
hdiutil create -quiet -volname "$name $version" -srcfolder "$stage/root" -format UDZO "$stage/image.dmg"
hdiutil verify -quiet "$stage/image.dmg"
shasum -a 256 "$stage/image.dmg" | awk '{print $1}' > "$stage/image.sha256"
mv "$stage/image.dmg" "build/release/$name-$version.dmg"
mv "$stage/image.sha256" "build/release/$name-$version.dmg.sha256"
echo "build/release/$name-$version.dmg"
