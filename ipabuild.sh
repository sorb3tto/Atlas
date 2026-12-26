#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
build_dir="$PWD/build"
mkdir -p "$build_dir"

if [[ -z "${DEVELOPER_DIR:-}" && "$(xcode-select -p)" == /Library/Developer/CommandLineTools ]]; then
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

xcodebuild -project Atlas.xcodeproj \
-scheme Atlas \
-configuration Release \
-destination 'generic/platform=iOS' \
-derivedDataPath "$build_dir/DerivedDataApp" \
CODE_SIGNING_ALLOWED=NO \
clean build

stage="$(mktemp -d "$build_dir/ipa.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$build_dir/DerivedDataApp/Build/Products/Release-iphoneos/Atlas.app"
mkdir "$stage/Payload"
ditto "$app" "$stage/Payload/Atlas.app"
(
cd "$stage"
zip -qry Atlas.ipa Payload
unzip -tq Atlas.ipa
unzip -Z1 Atlas.ipa Payload/Atlas.app/Atlas Payload/Atlas.app/Info.plist
)
mv -f "$stage/Atlas.ipa" "$build_dir/Atlas.ipa"
