#!/bin/bash

set -uo pipefail

cd "$(dirname "$0")/.." || exit 1

WORKSPACE="./Example/Workspace.xcworkspace"
SCHEME="ColorfulApp"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-/private/tmp/colorfulx-deriveddata}"

format_output() {
    if command -v xcbeautify >/dev/null 2>&1; then
        xcbeautify -qq
    else
        cat
    fi
}

test_build() {
    local DESTINATION="$1"
    local PRODUCTS="$DERIVED_DATA_PATH/Build/Products/$2"
    local XCODEBUILD_ARGS=(
        -workspace "$WORKSPACE"
        -scheme "$SCHEME"
        -destination "$DESTINATION"
        -configuration Release
        -derivedDataPath "$DERIVED_DATA_PATH"
    )

    echo "[*] test build for $DESTINATION"
    xcodebuild \
        "${XCODEBUILD_ARGS[@]}" \
        clean build \
        CODE_SIGN_IDENTITY="" \
        CODE_SIGNING_ALLOWED=NO \
        | format_output
    local EXIT_CODE=${PIPESTATUS[0]}
    echo "[*] finished with exit code $EXIT_CODE"
    if [ "$EXIT_CODE" -ne 0 ]; then
        echo "[!] failed to build for $DESTINATION"
        exit 1
    fi
    if [ -z "$(find "$PRODUCTS/ColorfulX_ColorfulX.bundle" -name default.metallib)" ]; then
        echo "[!] missing precompiled Metal library for $DESTINATION"
        exit 1
    fi
}

test_build "generic/platform=macOS" Release
test_build "generic/platform=macOS,variant=Mac Catalyst" Release-maccatalyst
test_build "generic/platform=iOS" Release-iphoneos
test_build "generic/platform=iOS Simulator" Release-iphonesimulator
test_build "generic/platform=tvOS" Release-appletvos
test_build "generic/platform=tvOS Simulator" Release-appletvsimulator
test_build "generic/platform=xrOS" Release-xros
test_build "generic/platform=xrOS Simulator" Release-xrsimulator

echo "[*] all builds succeeded"
