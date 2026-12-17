#!/bin/bash

# Fail if error occurs
set -e

SCHEME="Systems"
PLATFORM="iOS"

BUILD_DIR=".build"

case $PLATFORM in
"iOS")
CONFIG_FOLDER="${CONFIGURATION}-iphoneos"
;;
"iOS Simulator")
CONFIG_FOLDER="${CONFIGURATION}-iphonesimulator"
;;
esac

OUTPUT_DIR="$BUILD_DIR/Build/Products/$CONFIG_FOLDER"

# An unsigned parent build exports these. Leave them unset for a normal signed build.
SIGNING_SETTINGS=()
if [ -n "${CODE_SIGNING_ALLOWED+x}" ]; then
    SIGNING_SETTINGS+=(CODE_SIGNING_ALLOWED="${CODE_SIGNING_ALLOWED}")
fi
if [ -n "${CODE_SIGNING_REQUIRED+x}" ]; then
    SIGNING_SETTINGS+=(CODE_SIGNING_REQUIRED="${CODE_SIGNING_REQUIRED}")
fi
if [ -n "${CODE_SIGN_IDENTITY+x}" ]; then
    SIGNING_SETTINGS+=(CODE_SIGN_IDENTITY="${CODE_SIGN_IDENTITY}")
fi

xcodebuild -workspace Systems.xcworkspace -scheme $SCHEME -configuration ${CONFIGURATION} -destination "generic/platform=$PLATFORM" -derivedDataPath $BUILD_DIR BITCODE_GENERATION_MODE=bitcode "${SIGNING_SETTINGS[@]}"
        
cp -Rf "$OUTPUT_DIR/Systems.framework" "${BUILT_PRODUCTS_DIR}/"
