#!/bin/bash

set -uo pipefail

cd "$(dirname "$0")/.." || exit 1

WORKSPACE="./Example/Workspace.xcworkspace"
SCHEME="ColorfulApp"

format_output() {
    if command -v xcbeautify >/dev/null 2>&1; then
        xcbeautify -qq
    else
        cat
    fi
}

test_build() {
    local DESTINATION="$1"
    local XCODEBUILD_ARGS=(
        -workspace "$WORKSPACE"
        -scheme "$SCHEME"
        -destination "$DESTINATION"
        -configuration Release
    )
    if [ -n "${DERIVED_DATA_PATH:-}" ]; then
        XCODEBUILD_ARGS+=(-derivedDataPath "$DERIVED_DATA_PATH")
    fi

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
}

test_build "generic/platform=macOS"
test_build "generic/platform=macOS,variant=Mac Catalyst"
test_build "generic/platform=iOS"
test_build "generic/platform=iOS Simulator"
test_build "generic/platform=tvOS"
test_build "generic/platform=tvOS Simulator"
test_build "generic/platform=xrOS"
test_build "generic/platform=xrOS Simulator"

echo "[*] all builds succeeded"
