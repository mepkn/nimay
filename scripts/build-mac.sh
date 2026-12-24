#!/bin/bash
# Builds bin/Nimay.app; `--install` also puts it in /Applications and starts it.
# The Release workflow sets COMMIT (turns the update check on) and ARCHS="arm64 x86_64".
set -euo pipefail
cd "$(dirname "$0")/.."
A=bin/Nimay.app
rm -rf "$A"; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
cp mac/Info.plist "$A/Contents/"
cp mac/AppIcon.icns "$A/Contents/Resources/"
plutil -replace NimayCommit -string "${COMMIT:-dev}" "$A/Contents/Info.plist"
for arch in ${ARCHS:-$(uname -m)}; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos13" mac/*.swift -o "bin/nimay-$arch"
done
lipo -create bin/nimay-* -output "$A/Contents/MacOS/nimay"; rm bin/nimay-*
# Without a certificate macOS ties the Bluetooth permission to the exact build; this ties it to the id.
codesign --force --sign - -r='designated => identifier "com.pknspace.nimay"' "$A"
if [ "${1:-}" = --install ]; then
  pkill -x nimay || true
  rm -rf /Applications/Nimay.app; cp -R "$A" /Applications/
  open /Applications/Nimay.app
fi
