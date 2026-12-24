#!/bin/bash
set -e
cd "$(dirname "$0")"
APP="$PWD/Праздничный лес.app"
BIN="$APP/Contents/MacOS/HolidayForest"
DMG_NAME="HolidayForest-1.0.dmg"
VOL_NAME="Holiday Forest"
FRAMEWORKS="-framework Cocoa -framework SwiftUI -framework ServiceManagement"
SRCS="Sources/*.swift"

PREFIX_ARGS=()
if swiftc -help 2>&1 | grep -q -- "-file-prefix-map"; then
    PREFIX_ARGS=("-file-prefix-map" "$PWD=.")
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp -f Resources/Info.plist "$APP/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp -f Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
for d in Resources/*.lproj; do [ -d "$d" ] && rm -rf "$APP/Contents/Resources/$(basename "$d")" && cp -R "$d" "$APP/Contents/Resources/"; done

echo "Building Holiday Forest (arm64)..."
swiftc -O -whole-module-optimization -gnone "${PREFIX_ARGS[@]}" -swift-version 5 -target arm64-apple-macosx13.0 $SRCS -o "/tmp/HolidayForest_arm64" -Xlinker -dead_strip $FRAMEWORKS

if swiftc -O -whole-module-optimization -gnone "${PREFIX_ARGS[@]}" -swift-version 5 -target x86_64-apple-macosx13.0 $SRCS -o "/tmp/HolidayForest_x86_64" -Xlinker -dead_strip $FRAMEWORKS 2>/dev/null; then
    echo "Building Universal Binary..."
    lipo -create "/tmp/HolidayForest_arm64" "/tmp/HolidayForest_x86_64" -output "$BIN"
    rm -f "/tmp/HolidayForest_arm64" "/tmp/HolidayForest_x86_64"
else
    mv "/tmp/HolidayForest_arm64" "$BIN"
fi

strip -S -x "$BIN" 2>/dev/null || strip -x "$BIN" 2>/dev/null || true
codesign --force --deep --sign - "$APP"
touch "$APP"
echo "BUILD OK: $APP"

DMG_STAGE="/tmp/HolidayForestDMG"
rm -rf "$DMG_STAGE" "$DMG_NAME"
mkdir -p "$DMG_STAGE"
cp -R "$APP" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"
if diskutil help image >/dev/null 2>&1; then
    diskutil image create from --format UDZO --volumeName "$VOL_NAME" "$DMG_STAGE" "$DMG_NAME"
else
    hdiutil create -volname "$VOL_NAME" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG_NAME"
fi
rm -rf "$DMG_STAGE"
echo "DMG OK: $PWD/$DMG_NAME"
