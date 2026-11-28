# Digital Paper Manager for iOS

This directory contains the native SwiftUI iPhone and iPad implementation. It implements the Sony Digital Paper pairing and REST protocol directly in Swift (`DPTCore`) and does not embed Electron or Python.

## Features

- Native Wi-Fi pairing (Diffie-Hellman key exchange, PIN verification, RSA-2048 registration) compatible with `dpt-rp1-py`
- Import existing `deviceid.dat` and `privatekey.dat` credentials from macOS via the Files app
- Bonjour discovery (`_digitalpaper._tcp`, `_dp_fujitsu._tcp`) with automatic IPv4 resolution and saved-address fallback
- Keychain credential storage (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) and trust-on-first-use (TOFU) TLS certificate pinning
- Folder browsing, creation, renaming, and deletion (with confirmation)
- PDF upload from the Files app, download with Quick Look preview/share, renaming, and deletion
- Receive PDFs from other apps (e.g. WeChat / Files via "Open in Digital Paper") with destination folder selection
- English and Simplified Chinese localization
- Privacy manifest (`PrivacyInfo.xcprivacy`) and local-network usage descriptions

## Prerequisites

- Full Xcode (iOS 17.0+ deployment target)
- XcodeGen (`brew install xcodegen`)
- An Apple ID (a free Personal Team is sufficient for local device testing; a paid Apple Developer account is required for TestFlight and App Store distribution)

## Build and Run

Generate the Xcode project:

```sh
cd ios
xcodegen generate
open DigitalPaperManager.xcodeproj
```

In Xcode, select your Team under **Signing & Capabilities**. If the default Bundle Identifier (`com.vrpolice.digital-paper-manager`) is unavailable for your account, change it to a unique identifier.

> `DigitalPaperManager.xcodeproj` is ignored by git so local signing settings (such as your Apple Team ID) are never committed.

## Command-line Core Checks

The protocol and cryptography core (`DPTCore`) can be verified from the command line:

```sh
cd ios/DPTCore
swift run DPTCoreChecks
```

## Privacy

Files, device addresses, and credentials stay on the device. Device communication stays on the local network, and the app includes no analytics, tracking, or remote backend.
