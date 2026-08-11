#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h}"
RUNTIME="$ROOT/node_modules/electron/dist/Electron.app"
OUT="$ROOT/dist/Digital Paper Manager.app"
STAGE="$ROOT/.package-stage"
BUNDLED_DPTRP1="$ROOT/.bundled-tools/dptrp1"
FILE_PROMISE="$ROOT/.native-build/file-promise.node"

[[ -d "$RUNTIME" ]] || { echo "Electron runtime missing; run npm install" >&2; exit 1; }
[[ -f "$ROOT/assets/app-icon.icns" ]] || { echo "Application icon missing: assets/app-icon.icns" >&2; exit 1; }
[[ "$(uname -m)" == "arm64" ]] || { echo "This build script currently targets Apple Silicon (arm64)." >&2; exit 1; }
"$ROOT/scripts/build-bundled-dptrp1.sh" >/dev/null
"$ROOT/scripts/build-file-promise.sh" >/dev/null
[[ -x "$BUNDLED_DPTRP1/dptrp1" ]] || { echo "Bundled dptrp1 build failed." >&2; exit 1; }
[[ -f "$FILE_PROMISE" ]] || { echo "Native File Promise build failed." >&2; exit 1; }
rm -rf "$OUT" "$STAGE"
mkdir -p "$ROOT/dist" "$STAGE/lib" "$STAGE/renderer"
cp -R "$RUNTIME" "$OUT"
cp "$ROOT/package.json" "$ROOT/main.js" "$ROOT/preload.js" "$STAGE/"
cp "$ROOT/lib/"*.js "$STAGE/lib/"
cp "$ROOT/renderer/"* "$STAGE/renderer/"

rm -f "$OUT/Contents/Resources/default_app.asar"
"$ROOT/node_modules/.bin/asar" pack "$STAGE" "$OUT/Contents/Resources/app.asar"
cp -R "$BUNDLED_DPTRP1" "$OUT/Contents/Resources/dptrp1"
mkdir -p "$OUT/Contents/Resources/native"
cp "$FILE_PROMISE" "$OUT/Contents/Resources/native/file-promise.node"
cp "$ROOT/assets/app-icon.icns" "$OUT/Contents/Resources/app-icon.icns"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier local.dpt.digital-paper-manager" "$OUT/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName Digital Paper Manager" "$OUT/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName Digital Paper Manager" "$OUT/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIconFile app-icon.icns" "$OUT/Contents/Info.plist"
/usr/bin/codesign --force --deep --sign - "$OUT"
rm -rf "$STAGE"
test -f "$OUT/Contents/Resources/app.asar"
/usr/bin/codesign --verify --deep --strict "$OUT"
echo "$OUT"
