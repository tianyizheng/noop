#!/bin/bash
# Build the household sideload IPA (unsigned; the linuxbox server re-signs on install).
# usage: personal/build-ios-ipa.sh <build-number> [out-dir]
# Run from the repo root on a Mac with Xcode + XcodeGen. Prints the IPA path last.
# Install: copy it to linuxbox and run noop-install.sh there (see PERSONAL.md).
set -euo pipefail
BUILD=${1:?usage: $0 <build-number> [out-dir]}
out=${2:-${TMPDIR:-/tmp}/noop-ipa-$BUILD}
dd=${DERIVED_DATA:-${TMPDIR:-/tmp}/noop-dd-release}
rm -rf "$out"; mkdir -p "$out/Payload"
xcodegen generate >/dev/null
# -disable-sandbox and the package sandbox flags let this run inside sandboxed agent sessions too.
xcodebuild -project Strand.xcodeproj -scheme NOOPiOS -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$dd" -IDEPackageSupportDisableManifestSandbox=1 -IDEPackageSupportDisablePluginExecutionSandbox=1 \
  BUNDLE_ID_PREFIX=local.household CURRENT_PROJECT_VERSION="$BUILD" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox' build > "$out/xcodebuild.log" 2>&1 \
  || { grep ' error:' "$out/xcodebuild.log" | head -20; echo "Build failed; log: $out/xcodebuild.log"; exit 1; }
git checkout -q -- StrandiOS/Resources/Info.plist 2>/dev/null || true   # xcodegen rewrites it
apps=("$dd/Build/Products/Release-iphoneos/"*.app)
test "${#apps[@]}" = 1
app="$out/Payload/NOOP Staging.app"
ditto "${apps[0]}" "$app"
if [ -d "$app/Watch" ]; then mv "$app/Watch" "$out/Watch"; fi
info(){ /usr/libexec/PlistBuddy -c "Print :$2" "$1/Info.plist"; }
# Must match the installed app or iOS treats it as a different app. Fail, never ship.
test "$(info "$app" CFBundleIdentifier)" = local.household.noop
test "$(info "$app" AppGroupIdentifier)" = group.local.household.noop.staging
test "$(info "$app/PlugIns/NOOPWidgets.appex" CFBundleIdentifier)" = local.household.noop.widgets
test "$(info "$app" CFBundleVersion)" = "$BUILD"
bash Tools/prepare-ios-sideload-app.sh "$app" >/dev/null
ipa="$out/NOOP-$(info "$app" CFBundleShortVersionString)-$BUILD.ipa"
(cd "$out" && zip -qry "$ipa" Payload && unzip -tq "$ipa" >/dev/null)
shasum -a 256 "$ipa"
echo "$ipa"
