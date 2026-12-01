#!/usr/bin/env bash
# Check local development tools and suggest brew bundle when tools are missing.
set -euo pipefail

required_commands=(actionlint pre-commit python3 shellcheck swiftformat swiftlint xcodebuild xcodegen xcrun)

missing=()
for command_name in "${required_commands[@]}"; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    missing+=("$command_name")
  fi
done

if [[ ${#missing[@]} -gt 0 ]]; then
  echo "Missing required tools: ${missing[*]}" >&2
  echo "Run: brew bundle" >&2
  exit 1
fi

developer_dir="$(xcode-select -p)"
if [[ "$developer_dir" == *CommandLineTools* ]]; then
  echo "xcode-select points to Command Line Tools; select full Xcode:" >&2
  echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer" >&2
  exit 1
fi

echo "Environment is ready."
