#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
xcrun swiftc Yiban/Core.swift Tests/main.swift -o "$temp/test"
"$temp/test"
xcodebuild -project Yiban.xcodeproj -scheme Yiban -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
