#!/usr/bin/env bash
# 从 iOS Xcode 工程构建一个未签名的、SideStore 可用的 IPA。
# 参考同账号 wordbook-app 的 scripts/build-ios-ipa.sh。
# 需要 macOS + Xcode（iOS SDK）。无需 Apple 开发者账号：SideStore 在设备上用用户 Apple ID 重签名。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="$ROOT/MyResume/MyResume.xcodeproj"
SCHEME="MyResume"
CONFIGURATION="${CONFIGURATION:-Release}"
OUTPUT_DIR="${1:-$ROOT/build/output}"
ARCHIVE_PATH="${ARCHIVE_PATH:-$ROOT/build/MyResume.xcarchive}"
IPA_NAME="${IPA_NAME:-MyResume-SideStore.ipa}"

if [[ ! -d "$PROJECT" ]]; then
  echo "error: Xcode project not found at $PROJECT" >&2
  exit 1
fi
command -v xcodebuild >/dev/null || { echo "error: xcodebuild not found (install Xcode)" >&2; exit 1; }

echo "==> Xcode: $(xcodebuild -version | tr '\n' ' ')"
mkdir -p "$ROOT/build" "$OUTPUT_DIR"

EXTRA_SETTINGS=()
if [[ -n "${BUNDLE_IDENTIFIER:-}" ]]; then
  EXTRA_SETTINGS+=("PRODUCT_BUNDLE_IDENTIFIER=$BUNDLE_IDENTIFIER")
fi

echo "==> Archive (unsigned device build, iOS 16)"
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE_PATH" \
  IPHONEOS_DEPLOYMENT_TARGET=16.0 \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  ${EXTRA_SETTINGS[@]+"${EXTRA_SETTINGS[@]}"} \
  archive

APP="$(find "$ARCHIVE_PATH/Products/Applications" -maxdepth 1 -type d -name '*.app' | head -n 1)"
if [[ -z "$APP" ]]; then
  echo "error: no .app found in archive" >&2
  exit 1
fi

echo "==> Package IPA"
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
mkdir -p "$STAGING/Payload"
cp -R "$APP" "$STAGING/Payload/"

IPA="$OUTPUT_DIR/$IPA_NAME"
(cd "$STAGING" && zip -qry "$IPA" Payload)

echo "==> Verify"
plutil -lint "$APP/Info.plist"
BUNDLE_ID="$(plutil -extract CFBundleIdentifier raw -o - "$APP/Info.plist")"
echo "Bundle ID: $BUNDLE_ID"
BIN="$(plutil -extract CFBundleExecutable raw -o - "$APP/Info.plist")"
lipo -info "$APP/$BIN"
unzip -t "$IPA" | tail -n 1
(cd "$OUTPUT_DIR" && shasum -a 256 "$IPA_NAME" | tee "$IPA_NAME.sha256")

echo "==> IPA ready: $IPA"
