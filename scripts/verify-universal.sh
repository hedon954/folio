#!/usr/bin/env bash
set -euo pipefail
app=${1:?expected a built .app path}
executable=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Contents/Info.plist")
lipo "$app/Contents/MacOS/$executable" -verify_arch arm64 x86_64
find "$app/Contents" -type f -print0 | while IFS= read -r -d '' binary; do
  case "$(file -b "$binary")" in
    *Mach-O*) lipo "$binary" -verify_arch arm64 x86_64 || { echo "Missing architecture: $binary" >&2; exit 1; } ;;
  esac
done
codesign --verify --deep --strict "$app"
