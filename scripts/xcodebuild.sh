#!/usr/bin/env bash
# Shared xcodebuild entry point for Make, documentation, and CI.
# Usage: scripts/xcodebuild.sh <build|test|local-release|universal>
# Run selected tests: TEST_FILTER=SwiftAppTests/SomeTests make test
set -euo pipefail

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
project_path="$root_dir/SwiftApp.xcodeproj"
derived_data_path="$root_dir/build/DerivedData"
action="${1:-build}"
config=Debug
destination="platform=macOS,arch=arm64"
arch_args=(ARCHS=arm64 ONLY_ACTIVE_ARCH=YES)

if [[ ! -d "$project_path" ]]; then
  echo "Generated project is missing. Run: make generate" >&2
  exit 1
fi

case "$action" in
  build | test) ;;
  local-release) action=build; config=Release ;;
  universal)
    action=build
    config=Release
    destination="generic/platform=macOS"
    derived_data_path="$root_dir/build/Universal"
    arch_args=("ARCHS=arm64 x86_64" ONLY_ACTIVE_ARCH=NO)
    ;;
  *)
    echo "Usage: $0 <build|test|local-release|universal>" >&2
    exit 2
    ;;
esac

mkdir -p "$root_dir/build/results"

xcodebuild_args=(
  -project "$project_path"
  -scheme SwiftApp
  -configuration "$config"
  -destination "$destination"
  -derivedDataPath "$derived_data_path"
  "${arch_args[@]}"
  CODE_SIGN_IDENTITY="${SIGN_IDENTITY:--}"
  CODE_SIGNING_REQUIRED=NO
)
if [[ ${2:-} == --app-path ]]; then
  xcodebuild "${xcodebuild_args[@]}" -showBuildSettings -json | python3 -c '
import json, os, sys
settings = next(t["buildSettings"] for t in json.load(sys.stdin) if t["target"] == "SwiftApp")
print(os.path.join(settings["TARGET_BUILD_DIR"], settings["FULL_PRODUCT_NAME"]))'
  exit
fi
if [[ "$action" == "test" ]]; then
  result_dir=$(mktemp -d "$root_dir/build/results/test.XXXXXXXX")
  result_bundle_path="$result_dir/Tests.xcresult"
  xcodebuild_args+=(-resultBundlePath "$result_bundle_path")
fi
if [[ "$action" == "build" ]]; then
  xcodebuild_args+=(-quiet)
fi
if [[ "$action" == "test" && -n "${TEST_FILTER:-}" ]]; then
  xcodebuild_args+=("-only-testing:$TEST_FILTER")
fi

set +e
xcodebuild "$action" "${xcodebuild_args[@]}"
status=$?
set -e

if [[ "$status" -ne 0 ]]; then
  echo "xcodebuild $action failed with status $status" >&2
  if [[ "$action" == test && -d "${result_bundle_path:-}" ]]; then
    echo "Result bundle: $result_bundle_path" >&2
    xcrun xcresulttool get test-results summary --path "$result_bundle_path" 2>/dev/null || true
    xcrun xcresulttool get build-results --path "$result_bundle_path" 2>/dev/null || true
  fi
  exit "$status"
fi
