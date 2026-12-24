# Nimay

One-click earbud switching between a Mac and an Android phone, for buds that can only hold one
connection.

## Features

- Mac: click the menu bar icon and the buds connect here; the phone lets go of them.
- Android: tap the Quick Settings tile (or **Connect here** in the app); the Mac lets go of them.
- Works over Bluetooth alone: no account or server, and internet only to look for updates.
- Picks the buds by itself when only one audio device is paired; otherwise choose them in the
  Mac menu or the Android app.
- Right-click the Mac icon for the menu, including **Open at Login**.
- Both apps check for updates when they start, and from **Check for Updates**.
- Anyone can use it; there is no sign-in.

## Stack

Swift · AppKit · IOBluetooth · CoreBluetooth · Java · Android SDK (no Gradle, no dependencies)

## Development

Needs Xcode's command line tools, JDK 17 and the Android SDK (platform 36). Pair the buds with both
devices first.

```bash
scripts/build-mac.sh --install       # builds, copies to /Applications and starts it
scripts/build-android.sh --install   # builds and installs on the phone connected by USB
```

Allow Bluetooth on the Mac, and Nearby devices on the phone, when asked.

## Scripts

| Command | What it does |
|---|---|
| `scripts/build-mac.sh [--install]` | Build `bin/Nimay.app` |
| `scripts/build-android.sh [--install]` | Build `bin/nimay.apk` |
| `scripts/connect.sh` | Same as clicking the Mac icon; bind it to a hotkey |

## Deployment

Run the [Release](.github/workflows/release.yml) workflow by hand (`gh workflow run release.yml`). It
builds both apps and attaches them to one GitHub Release tagged with the short commit SHA:

- Mac (macOS 13+, Apple silicon and Intel): [nimay-macos.zip](https://github.com/mepkn/nimay/releases/latest/download/nimay-macos.zip).
  It isn't notarized, so macOS blocks the first launch: allow it in System Settings → Privacy & Security.
- Android 13+: [nimay.apk](https://github.com/mepkn/nimay/releases/latest/download/nimay.apk).

`android/release.jks` and `release.jks.pass` sign the APK and are git-ignored; the workflow reads them
from the `ANDROID_KEYSTORE` (base64) and `ANDROID_KEYSTORE_PASS` secrets. Back them up: without them,
updating means uninstalling first.

## How it works

The buds refuse a second device while connected, so whoever wants them asks the other to let go
first. `mac/Link.swift` describes the messages.

- **Phone takes them**: it broadcasts a Bluetooth Low Energy service UUID ending in the buds'
  address for as long as it is connecting. The Mac listens for that while it has the buds.
- **Mac takes them**: the phone advertises a small service while it has the buds. The Mac writes the
  buds' address to it and gets an answer once they are free. If no phone shows up within 3 seconds
  it connects straight away.
- Android starts the app when the buds connect, however they were connected, and shows a silent
  notification while they are there (`HolderService`).
- Updates: release builds carry their commit SHA, so a different tag on the latest release means an
  update (`Update.swift`, `Updater.java`). Local builds say `dev` and don't check.
- Android has no public API to connect headphones; `Core.java` calls the hidden
  `BluetoothA2dp.connect`, which needs only the Nearby devices permission. A future Android version
  could block it.
- The tile does nothing while the phone is locked: Samsung doesn't pass the tap to the app. The Mac
  can still take the buds from a locked phone.
- Requests aren't authenticated: someone nearby who knows the buds' address could make either
  device let go of them. Nothing else is exposed.
