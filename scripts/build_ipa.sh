#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(awk '/MARKETING_VERSION:/ {gsub(/"/,"",$2); print $2; exit}' project.yml)
mkdir -p dist
xcodegen generate >/dev/null
ARCHIVE=DerivedData/TOAChat.xcarchive
rm -rf "$ARCHIVE" DerivedData/ipa "dist/TOAChat-${VERSION}-unsigned.ipa"
xcodebuild archive -project TOAChat.xcodeproj -scheme TOAChat -configuration Release -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO >DerivedData/archive.log 2>&1
APP="$ARCHIVE/Products/Applications/TOAChat.app"
mkdir -p DerivedData/ipa/Payload
cp -R "$APP" DerivedData/ipa/Payload/
(cd DerivedData/ipa && zip -qry "../../dist/TOAChat-${VERSION}-unsigned.ipa" Payload)
ls -lh "dist/TOAChat-${VERSION}-unsigned.ipa"
