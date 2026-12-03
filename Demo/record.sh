#!/bin/zsh
# Records the demo: Demo/record.sh <simulator id> [out.mp4]
# 1. The survey run reads every position the demo needs (not recorded).
# 2. The replay run plays the same gestures without reading the app, while
#    simctl records the screen. Each run starts from a fresh install.
# Then cut a loop from the take, e.g. with ffmpeg's trim filter (frame-accurate;
# the recording's timing is variable, so -ss seeking can land a second or two off).
set -e
cd "${0:A:h}/.."
UDID=${1:?usage: Demo/record.sh <simulator id> [out.mp4]}
OUT=${2:-take.mp4}
WORK=$(mktemp -d)
LAYOUT=$WORK/layout.json

xcodebuild build-for-testing -project CharacterRigging.xcodeproj -scheme Demo \
  -destination "id=$UDID" -derivedDataPath $WORK/dd -quiet
# XCTest records the screen and grabs a snapshot around every event; both stall the
# display, so the recording shows freezes. Turn them off.
# Kept next to the build products: the file finds them relative to itself.
RUNFILE=$WORK/dd/Build/Products/quiet.xctestrun
cp $WORK/dd/Build/Products/Demo_*.xctestrun $RUNFILE
plutil -replace DemoUITests.PreferredScreenCaptureFormat -string screenshots $RUNFILE
plutil -replace DemoUITests.SystemAttachmentLifetime -string keepNever $RUNFILE
plutil -replace DemoUITests.UserAttachmentLifetime -string keepNever $RUNFILE

xcrun simctl status_bar $UDID override --time 9:41 --batteryState charged --batteryLevel 100 \
  --cellularBars 4 --wifiBars 3 --dataNetwork wifi

run() {
  xcrun simctl uninstall $UDID dev.characterrigging.CharacterRigging 2>/dev/null || true
  TEST_RUNNER_DEMO_MODE=$1 TEST_RUNNER_DEMO_LAYOUT=$LAYOUT \
    xcodebuild test-without-building -xctestrun $RUNFILE -destination "id=$UDID" \
    -resultBundlePath $WORK/$1.xcresult -quiet
}

run survey
xcrun simctl io $UDID recordVideo --codec h264 --force "$OUT" &
REC=$!
sleep 2
run replay
sleep 1
kill -INT $REC; wait $REC
echo "Recorded $OUT"
