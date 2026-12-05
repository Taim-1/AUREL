#!/usr/bin/env bash
set -euo pipefail

if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter SDK is required." >&2
  exit 1
fi

if [[ ! -d android ]]; then
  flutter create --platforms=android --org com.aurel --project-name aurel .
fi
