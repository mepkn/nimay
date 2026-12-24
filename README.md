# Nimay

One-click earbud switching between a Mac and an Android phone, for buds that can only hold one
connection.

## Features

- Mac: click the menu bar icon and the buds connect here; the phone lets go of them.
- Android: tap the Quick Settings tile (or **Connect here** in the app); the Mac lets go of them.
- Works over Bluetooth alone: no internet, account or server.
- Picks the buds by itself when only one audio device is paired; otherwise choose them in the
  Mac menu or the Android app.
- Right-click the Mac icon for the menu, including **Open at Login**.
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

None: both apps are built and installed locally. `android/release.jks` and `release.jks.pass` sign the
APK and are git-ignored. Back them up: without them, updating means uninstalling first.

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
- Android has no public API to connect headphones; `Core.java` calls the hidden
  `BluetoothA2dp.connect`, which needs only the Nearby devices permission. A future Android version
  could block it.
- The tile does nothing while the phone is locked: Samsung doesn't pass the tap to the app. The Mac
  can still take the buds from a locked phone.
- Requests aren't authenticated: someone nearby who knows the buds' address could make either
  device let go of them. Nothing else is exposed.
