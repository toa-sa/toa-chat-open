#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."

SIM_ID="${TOA_SIMULATOR_ID:-}"
if [ -z "$SIM_ID" ]; then
    SIM_ID=$(xcrun simctl list devices available | awk -F'[()]' '/iPhone/ && /Booted/ {print $2; exit}')
fi
if [ -z "$SIM_ID" ]; then
    SIM_ID=$(xcrun simctl list devices available | awk -F'[()]' '/iPhone/ && !/unavailable/ {print $2; exit}')
fi
if [ -z "$SIM_ID" ]; then
    echo "لم يتم العثور على محاكي iPhone متاح."
    exit 1
fi

echo "1/3 توليد المشروع..."
xcodegen generate >/dev/null

DEST="platform=iOS Simulator,id=$SIM_ID"
echo "2/3 اختبارات الوحدة..."
xcodebuild test -project TOAChat.xcodeproj -scheme TOAChat -only-testing:TOAChatTests -destination "$DEST" -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO -quiet

echo "3/3 اختبارات الواجهة..."
xcodebuild test -project TOAChat.xcodeproj -scheme TOAChat -only-testing:TOAChatUITests -destination "$DEST" -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO -quiet

echo "QA PASSED ✅"
