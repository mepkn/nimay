#!/bin/bash
# Builds bin/Nimay.app; `--install` also puts it in /Applications and starts it.
set -euo pipefail
cd "$(dirname "$0")/.."
A=bin/Nimay.app
rm -rf "$A"; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
cp mac/Info.plist "$A/Contents/"
cp mac/AppIcon.icns "$A/Contents/Resources/"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos13" mac/*.swift -o "$A/Contents/MacOS/nimay"
# Without a certificate macOS ties the Bluetooth permission to the exact build; this ties it to the id.
codesign --force --sign - -r='designated => identifier "com.pknspace.nimay"' "$A"
if [ "${1:-}" = --install ]; then
  pkill -x nimay || true
  rm -rf /Applications/Nimay.app; cp -R "$A" /Applications/
  open /Applications/Nimay.app
fi
