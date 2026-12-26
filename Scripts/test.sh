#!/bin/sh
# Run the local model and map checks on a Mac with Xcode installed.
set -eu
cd "$(dirname "$0")/.."
temp_dir=$(mktemp -d "${TMPDIR:-/tmp}/instagram-like.XXXXXX")
trap 'rm -rf "$temp_dir"' EXIT
xcrun swiftc -parse-as-library -O \
    InstagramLike/Models/StreamingSave.swift \
    InstagramLike/Models/FeedNavigation.swift \
    InstagramLike/Models/ProfileCounts.swift \
    InstagramLike/Models/ProfileImport.swift \
    InstagramLike/Models/InboxNote.swift \
    InstagramLike/Models/OfflineAtlas.swift \
    InstagramLike/Models/ImageCropGeometry.swift \
    Tests/OfflineTests.swift -o "$temp_dir/offline-tests"
"$temp_dir/offline-tests" "$PWD/InstagramLike/Media"
xcrun python3 -B Tests/ProfileBridgeTests.py

# The full stores import SwiftUI and UIKit. An optional simulator ID runs them
# on iOS without installing an app or touching an existing profile.
if [ "$#" -gt 0 ]; then
    xcrun --sdk iphonesimulator swiftc -parse-as-library -whole-module-optimization \
        -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
        -target "$(uname -m)-apple-ios17.0-simulator" \
        InstagramLike/App/RootView.swift InstagramLike/Models/*.swift \
        InstagramLike/Components/*.swift InstagramLike/Screens/*.swift \
        Tests/SimulatorTests.swift -o "$temp_dir/simulator-tests"
    xcrun simctl spawn "$1" "$temp_dir/simulator-tests"
fi
