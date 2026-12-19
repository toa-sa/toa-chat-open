#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate >/dev/null
xcodebuild -project TOAChat.xcodeproj -scheme TOAChatControl -configuration Release -destination 'platform=macOS' -derivedDataPath DerivedData build -quiet

APP="DerivedData/Build/Products/Release/TOAChatControl.app"
mkdir -p MacDashboard/build
rm -rf MacDashboard/build/TOAChatControl.app
cp -R "$APP" MacDashboard/build/TOAChatControl.app
echo "$PWD/MacDashboard/build/TOAChatControl.app"
