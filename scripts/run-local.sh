#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=$(./scripts/xcodebuild.sh build --app-path)
swift scripts/quit-app.swift "$app"
open -n "$app"
