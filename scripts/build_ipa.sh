#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
rm -rf build/
mkdir -p build

echo "Building MemoryLab..."
xcodebuild \
  -project lara.xcodeproj \
  -scheme lara \
  -configuration Release \
  -sdk iphoneos \
  -arch arm64e \
  -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGN_ENTITLEMENTS="Config/lara.entitlements" \
  archive \
  -archivePath "$PWD/build/lara.xcarchive" \
  -quiet 2>&1 | tee build/xcodebuild.log

APP_PATH="$PWD/build/lara.xcarchive/Products/Applications/lara.app"
if [ ! -d "$APP_PATH" ]; then
  echo "Missing app at $APP_PATH" >&2
  exit 1
fi

rm -rf "$PWD/build/Payload"
mkdir -p "$PWD/build/Payload"
cp -R "$APP_PATH" "$PWD/build/Payload/"

plutil -replace UIFileSharingEnabled -bool YES "$PWD/build/Payload/lara.app/Info.plist"

if ! command -v ldid >/dev/null 2>&1; then
  echo "ERROR: ldid not installed. Install with: brew install ldid" >&2
  exit 1
fi
ldid -SConfig/lara.entitlements "$PWD/build/Payload/lara.app/lara"

(cd "$PWD/build" && /usr/bin/zip -qry MemoryLab.ipa Payload)
rm -rf "$PWD/build/Payload"

echo
echo "build successful: build/MemoryLab.ipa"
