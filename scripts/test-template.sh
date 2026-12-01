#!/usr/bin/env bash
# Exercise the files a new repository receives, with a different product identity.
set -euo pipefail
cd "$(dirname "$0")/.."
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
mkdir "$sandbox/project"
git archive HEAD | tar -x -C "$sandbox/project"
cd "$sandbox/project"
git init -q
product='Template Smoke 拾页'
make init <<ANSWERS
$product
com.example.template-smoke
example/template-smoke
1.2.3
42
y
ANSWERS
make setup
make release
export INSTALL_DIR="$sandbox/Applications"
make upgrade
make upgrade
app="$INSTALL_DIR/$product.app"
binary="$app/Contents/MacOS/$product"
[[ "$(lipo "$binary" -archs)" == arm64 ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")" == com.example.template-smoke ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :UpdateRepository' "$app/Contents/Info.plist")" == example/template-smoke ]]
codesign --verify --strict "$app"
universal=$(./scripts/xcodebuild.sh universal --app-path)
./scripts/verify-universal.sh "$universal"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
[[ "$version" == 1.2.3 ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist")" == 42 ]]
test -s "build/release/$product-$version.dmg"
