#!/bin/sh
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$(cd "$HERE/../../tweak/Sources" && pwd)
SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
OUT="$HERE/build/LikedSongsSettingsPreviewHarness.app"
mkdir -p "$OUT"
xcrun -sdk iphonesimulator clang -target arm64-apple-ios17.0-simulator -isysroot "$SDK" \
    -fobjc-arc -g -O0 -Wall -Werror -Wno-deprecated-declarations -I"$SRC" \
    "$HERE/main.m" "$HERE/stubs.m" "$HERE/../app-stubs.m" "$HERE/../scene.m" \
    "$SRC/Shared/SettingsPreview/ScreenPreview.m" "$SRC/Native/Home/HomeSettings.m" "$SRC/Redesigned/Library/LibrarySettings.m" "$SRC/Native/Home/HomeGradientChoices.m" "$SRC/Native/Home/HomeGradientSwatches.m" "$SRC/Native/Appearance/SGSwatchCell.m" "$SRC/Redesigned/Kit/SGRMiniatures.m" \
    "$SRC/Settings/SGPage.m" "$SRC/Settings/SGPageStyle.m" "$SRC/Settings/SGRestartBar.m" \
    "$SRC/Settings/SGModPage.m" "$SRC/Settings/SGPictureCell.m" "$SRC/Settings/SGGlowSwitch.m" \
    "$SRC/Core/SGLog.m" "$SRC/Core/SGPrefs.m" "$SRC/Core/SGViewTree.m" "$SRC/Core/SGGlass.m" "$SRC/Core/SGBackdropLuma.m" \
    "$SRC/Core/SGLegacyGlass.m" "$SRC/Core/SGGlassTouch.m" "$SRC/Core/SGFlagForce.m" "$SRC/Core/SGUIMode.m" \
    -framework UIKit -framework QuartzCore -framework CoreGraphics -framework CoreImage -framework Foundation -framework Accelerate \
    -o "$OUT/LikedSongsSettingsPreviewHarness"
cat > "$OUT/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>LikedSongsSettingsPreviewHarness</string>
<key>CFBundleIdentifier</key><string>com.vitrine.likedsongssettingspreviewharness</string>
<key>CFBundleName</key><string>Vitrine Liked Songs Preview</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>UIUserInterfaceStyle</key><string>Dark</string>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict>
  <key>UIApplicationSupportsMultipleScenes</key><false/>
  <key>UISceneConfigurations</key><dict>
    <key>UIWindowSceneSessionRoleApplication</key><array><dict>
      <key>UISceneConfigurationName</key><string>Default</string>
      <key>UISceneDelegateClassName</key><string>SGRHarnessScene</string>
    </dict></array>
  </dict>
</dict>
</dict></plist>
PLIST
codesign --force --sign - "$OUT"
echo "built $OUT"
