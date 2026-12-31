#!/bin/sh
# Builds the Audio effects page harness for the simulator: Shared/AudioEffects' page, the Settings/ framework,
# AudioEffectsSettings.m and the engine's curve math (SGDSPFilters.m) as they are in the tweak, stubs.m for
# the rest of the engine.
set -e
SRC=$(cd "$(dirname "$0")/../../tweak/Sources" && pwd)
FX="$SRC/Shared/AudioEffects"
OUT=$(dirname "$0")/build
rm -rf "$OUT"; mkdir -p "$OUT/AmbientSettingsPageHarness.app"

SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun -sdk iphonesimulator clang -target arm64-apple-ios17.0-simulator -fobjc-arc -g -O0 -DSG_AMBIENT_HARNESS=1 \
    -I"$SRC" -I"$FX" -isysroot "$SDK" -Wall -Werror -Wno-deprecated-declarations \
    "$(dirname "$0")/../app-stubs.m" "$(dirname "$0")/main.m" "$(dirname "$0")/../scene.m" "$(dirname "$0")/stubs.m" \
    "$FX"/AudioEffectsSettings.m "$SRC"/Shared/Ambient/AmbientSettings.m "$SRC"/Shared/Ambient/AmbientScenes.m "$SRC"/Shared/Ambient/AmbientRenderer.m "$SRC"/Shared/Ambient/AmbientStandalone.m "$FX"/SGDSPAmbient.m \
    "$SRC"/Settings/SGPage.m "$SRC"/Settings/SGPageStyle.m "$SRC"/Settings/SGRestartBar.m "$SRC"/Settings/SGModPage.m "$SRC"/Settings/SGPictureCell.m "$SRC"/Settings/SGGlowSwitch.m \
    "$SRC"/Core/SGLog.m "$SRC"/Core/SGPrefs.m "$SRC"/Core/SGViewTree.m "$SRC"/Core/SGGlass.m "$SRC"/Core/SGBackdropLuma.m "$SRC"/Core/SGLegacyGlass.m "$SRC"/Core/SGGlassTouch.m "$SRC"/Core/SGFlagForce.m "$SRC"/Core/SGUIMode.m \
    -framework AVFAudio -framework AudioToolbox -framework UIKit -framework QuartzCore -framework CoreGraphics -framework UniformTypeIdentifiers -framework Accelerate -framework Foundation \
    -o "$OUT/AmbientSettingsPageHarness.app/AmbientSettingsPageHarness"

cat > "$OUT/AmbientSettingsPageHarness.app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>AmbientSettingsPageHarness</string>
<key>CFBundleIdentifier</key><string>com.vojta.ambientsettingspageharness</string>
<key>CFBundleName</key><string>AmbientSettingsPageHarness</string>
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
echo "built $OUT/AmbientSettingsPageHarness.app"
