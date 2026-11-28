# Digital Paper Manager

<p align="center"><img src="assets/app-icon.png" width="160" alt="Digital Paper Manager app icon"></p>

English | [简体中文](README.zh-CN.md)

Digital Paper Manager is an open-source macOS document manager for the Sony DPT-RP1. It is built with Electron and communicates with the device through a bundled, self-contained `dptrp1` CLI built from [`janten/dpt-rp1-py`](https://github.com/janten/dpt-rp1-py).

> This is an independent community project. It is not an official Sony product and is not affiliated with or endorsed by Sony.

## Features

- Discovers DPT-RP1 devices through Bonjour/mDNS at startup and saves changed IP addresses
- Supports manual IP addresses and serial-assisted discovery
- English and Simplified Chinese UI; follows the macOS language on first launch and can be changed in Settings
- Guides first-time pairing and uses local `deviceid.dat` and `privatekey.dat` credentials
- Browses, creates, and deletes device folders
- Uploads, downloads, and deletes PDF documents
- Accepts PDFs dragged from Finder into a device folder and uses native macOS File Promises for one-step drag-out downloads
- Requires confirmation before every delete operation
- Reads and saves `~/.dptrp1/config`
- Provides clear guidance for corporate networks, missing credentials, and connection failures

## Screenshots

Screenshots will be added to a future release. QA screenshots that might expose device or document information are intentionally excluded from the repository.

## Requirements and Supported Devices

- Apple Silicon Mac (the current build targets arm64)
- Sony DPT-RP1; other Digital Paper models have not been verified
- No separate Python, pipx, background service, or helper script is required for the release build

The release app bundles a pinned `dpt-rp1-py` revision, a Python runtime, and the required Python packages. An external `dptrp1` path can still be selected in Settings as an advanced override. Sony firmware is not included.

## Installation and Gatekeeper

Download the ZIP from GitHub Releases, extract it, and move **Digital Paper Manager.app** to Applications. The local build uses an ad-hoc signature and is **not notarized by Apple**. On first launch, you may need to Control-click the app in Finder and choose **Open**.

## Building from Source

```bash
npm install
npm test
npm run build:mac
```

Source builds also require Python 3, Xcode Command Line Tools, Node N-API headers, and network access. Python builds the pinned CLI runtime, while Objective-C++ builds the native macOS File Promise component. These are build-time dependencies only; the target Mac does not need them. Build caches are stored in ignored build directories.

The app is written to `dist/Digital Paper Manager.app`. Application code is stored in `app.asar`, while the standalone CLI is placed in the app Resources directory. Run `npm run release:zip` to create a local arm64 release ZIP; the command never uploads or publishes anything.

## First Connection and Pairing

The app starts normally even when no configuration exists. At startup it first attempts Bonjour/mDNS discovery using the saved serial number, saves the discovered address, and then synchronizes the library. If mDNS is unavailable, it falls back to the saved manual address.

To pair a new device:

1. Connect the Mac and Digital Paper to the same network.
2. Turn Wi-Fi off and on again on the device. The discovery window is usually available for only a few minutes.
3. Open **Settings**, use **Find Device**, or enter the current device IP manually.
4. Choose **Pair New Device** and enter the code shown on the device.

A pairing code cannot be used to reverse-lookup the device IP. Existing valid credentials do not require pairing again. Before re-pairing, the app backs up existing credentials; if pairing fails, the original files are restored.

## Corporate Network Limitations

Corporate Wi-Fi may block mDNS or prevent devices from communicating through client isolation. Enter the device IP manually when discovery fails. If the IP is still unreachable, ask the network administrator to allow device-to-device traffic.

## Folder and Document Management

After connecting, you can browse folders and upload or download PDFs. Right-click any folder except the `Document` root and choose **Rename** to change its name. Rename validates the new name, prevents sibling-name collisions, and verifies the result with the device. Only `.pdf` paths returned by `list-documents` are displayed as documents. Deleting a document or folder always opens a confirmation dialog; deletion on the device is normally irreversible.

PDFs can be dropped from Finder onto the current folder or a folder in the sidebar. Device PDFs can be dragged to Finder in one step: macOS supplies the destination through a native File Promise, and the app downloads directly to that location after the drop. No pre-download cache or second drag is required. Dragging files into the app also remains a single-step upload; the highlighted folder determines the destination.

## Privacy

Configuration and credentials remain in `~/.dptrp1/`. They are never copied into the application or repository. This project does not include user credentials, device keys, device document listings, Sony firmware, or proprietary Sony resources. Do not attach `*.dat` files, configuration contents, logs, or screenshots containing device information to public issues.

## Troubleshooting

- **Device not found:** Turn device Wi-Fi off and on, retry promptly, or enter its current IP manually.
- **Missing credentials:** Open Settings and choose **Pair New Device**.
- **Authentication failed:** Confirm that `deviceid.dat` and `privatekey.dat` came from the same successful pairing.
- **Bundled dptrp1 missing:** Reinstall the complete app. Development mode can use an external absolute path.
- **Corporate network:** Check mDNS blocking and client-isolation policies.
- **Gatekeeper prevents launch:** Follow the Control-click → Open procedure above.

## Development and Testing

Run `npm test`. Tests use the documentation address `192.0.2.10` and fictional serial number `5000000`; they do not connect to a real device. Real-device verification should be limited to automatic discovery, `list-folders`, `list-documents`, and UI loading. Do not upload, delete, or re-pair during automated testing.

### iPhone and iPad

A native SwiftUI implementation for iPhone and iPad is available in [`ios/`](ios/README.md). It implements the Digital Paper pairing and HTTPS protocol directly in Swift (without Electron or Python), with Bonjour discovery, Keychain credential storage, trust-on-first-use certificate pinning, full folder and PDF management, Quick Look preview, "Open in Digital Paper" PDF import with folder selection, and English / Simplified Chinese localization.

## GitHub Releases

Maintainers can run `npm run release:zip` to create `dist/Digital-Paper-Manager-mac-arm64.zip`, inspect it, and upload it manually to GitHub Releases. `dist/` is ignored, and no build script publishes automatically.

## Acknowledgements and License

Thanks to [janten/dpt-rp1-py](https://github.com/janten/dpt-rp1-py) and [Electron](https://www.electronjs.org/). This project invokes `dptrp1` as a separate CLI process and does not claim authorship or ownership of upstream code. Third-party licenses bundled with the release are located at `Contents/Resources/dptrp1/THIRD_PARTY_LICENSES/`.

This project, including the original application icon in `assets/`, is distributed under the [MIT License](LICENSE). Sony and Digital Paper are trademarks of their respective owners. The icon does not use Sony logos or proprietary Sony artwork. This project contains no official Sony firmware or proprietary Sony resources and is not an official Sony product.
