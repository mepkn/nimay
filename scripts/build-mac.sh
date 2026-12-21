#!/bin/bash
# Builds bin/Kaan.app; `--install` also puts it in /Applications and starts it.
set -euo pipefail
cd "$(dirname "$0")/.."
A=bin/Kaan.app
rm -rf "$A"; mkdir -p "$A/Contents/MacOS"
cp mac/Info.plist "$A/Contents/"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos13" mac/*.swift -o "$A/Contents/MacOS/kaan"
# Without a certificate macOS ties the Bluetooth permission to the exact build; this ties it to the id.
codesign --force --sign - -r='designated => identifier "com.pknspace.kaan"' "$A"
if [ "${1:-}" = --install ]; then
  pkill -x kaan || true
  rm -rf /Applications/Kaan.app; cp -R "$A" /Applications/
  open /Applications/Kaan.app
fi
