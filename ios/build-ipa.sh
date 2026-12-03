#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
IOS_DIR="$ROOT_DIR/ios"
OUT_DIR="$ROOT_DIR/dist"
DERIVED_DIR="$IOS_DIR/DerivedData/ipa-build"

VERSION="${1:-}"
if [ -z "$VERSION" ]; then
  VERSION="$(awk -F': ' '/MARKETING_VERSION:/ {print $2; exit}' "$IOS_DIR/project.yml" | tr -d '[:space:]')"
fi
BUILD_NUMBER="${2:-$(awk -F': ' '/CURRENT_PROJECT_VERSION:/ {print $2; exit}' "$IOS_DIR/project.yml" | tr -d '[:space:]')}"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "Error: xcodegen is required (brew install xcodegen)" >&2
  exit 1
fi

echo "==> Generating Xcode project..."
(cd "$IOS_DIR" && xcodegen generate)

echo "==> Building unsigned Release app (v${VERSION}, build ${BUILD_NUMBER})..."
rm -rf "$DERIVED_DIR"
xcodebuild \
  -project "$IOS_DIR/DigitalPaperManager.xcodeproj" \
  -scheme DigitalPaperManager \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$DERIVED_DIR" \
  MARKETING_VERSION="$VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  clean build

APP_PATH="$DERIVED_DIR/Build/Products/Release-iphoneos/Digital Paper.app"
if [ ! -d "$APP_PATH" ]; then
  echo "Error: built app not found at $APP_PATH" >&2
  exit 1
fi

STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR"' EXIT
mkdir -p "$STAGE_DIR/Payload" "$OUT_DIR"
cp -R "$APP_PATH" "$STAGE_DIR/Payload/"

# Ensure no local provisioning profiles or signatures are bundled
rm -rf "$STAGE_DIR/Payload/Digital Paper.app/embedded.mobileprovision" \
       "$STAGE_DIR/Payload/Digital Paper.app/_CodeSignature"

IPA_NAME="Digital-Paper-Manager-iOS-${VERSION}.ipa"
IPA_PATH="$OUT_DIR/$IPA_NAME"
rm -f "$IPA_PATH"

echo "==> Packaging $IPA_PATH..."
(cd "$STAGE_DIR" && zip -qr "$IPA_PATH" Payload)

SIZE="$(stat -f%z "$IPA_PATH")"
SHA256="$(shasum -a 256 "$IPA_PATH" | awk '{print $1}')"

echo ""
echo "Unsigned IPA ready:"
echo "  Path:   $IPA_PATH"
echo "  Size:   $SIZE bytes"
echo "  SHA256: $SHA256"
