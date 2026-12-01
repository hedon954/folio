#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=$(./scripts/xcodebuild.sh local-release --app-path)
exec python3 -B scripts/install-app.py "$app" "${INSTALL_DIR:-/Applications}"
