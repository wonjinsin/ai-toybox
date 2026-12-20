#!/bin/sh
# Writes this app's result of every method for each photo in simple-camera/compare-set/originals/
# into compare-set/<method>/, using the real models and shader on the iOS simulator.
# The folder is git-ignored; it may hold real faces. COMPARE_SET_DIR picks another folder.
set -eu

cd "$(dirname "$0")/.."
set_dir="$(cd "${COMPARE_SET_DIR:-../compare-set}" && pwd)"
destination="${DESTINATION:-platform=iOS Simulator,name=iPhone 17 Pro}"

TEST_RUNNER_COMPARE_SET_DIR="$set_dir" xcodebuild test -scheme SimpleCamera \
  -destination "$destination" -derivedDataPath build/DerivedData \
  -only-testing:SimpleCameraTests/CompareSetExport
find "$set_dir" -mindepth 2 -type f -not -path "$set_dir/originals/*"
