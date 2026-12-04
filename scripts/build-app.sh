#!/bin/bash
# Builds Eva.app and Eva.dmg into ./build.
#   scripts/build-app.sh            release build + Eva.dmg (drag Eva into Applications)
#   scripts/build-app.sh --debug    debug build (faster to compile, no DMG)
#   scripts/build-app.sh --install  also copy to /Applications
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
CONFIG=release
INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --debug) CONFIG=debug ;;
    --install) INSTALL=1 ;;
  esac
done

say() { printf '\033[1m==>\033[0m %s\n' "$*"; }

# The version is the release tag: EVA_VERSION in CI (tag v1.2.3 → 1.2.3), otherwise the
# nearest v* tag. Settings → About shows the full description, so a build made after a tag
# reads like 1.2.3-4-gabc1234 (4 commits later) and an uncommitted one ends in -dirty.
DESCRIBE="$(git -C "$ROOT" describe --tags --match 'v[0-9]*' --dirty 2>/dev/null || true)"
DESCRIBE="${DESCRIBE#v}"
VERSION="${EVA_VERSION:-${DESCRIBE%%-*}}"
VERSION="${VERSION:-0.0.0}"
VERSION_LABEL="${EVA_VERSION:-${DESCRIBE:-$VERSION}}"
BUILD_NUMBER="$(date +%Y%m%d%H%M)"
BUNDLE_ID="app.eva.mac"
APP="$ROOT/build/Eva.app"

say "Fetching bundled assets (model server, Linux kernel, fonts)"
"$ROOT/scripts/fetch-assets.sh" >/dev/null

say "Compiling ($CONFIG)"
swift build -c "$CONFIG" --product Eva
swift build -c "$CONFIG" --product evactl
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

say "Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Fonts" "$APP/Contents/Resources/llama" "$APP/Contents/Resources/Guest" "$APP/Contents/Resources/models"
cp "$BIN_DIR/Eva" "$BIN_DIR/evactl" "$APP/Contents/MacOS/"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$ROOT/.cache/fonts/"*.ttf "$APP/Contents/Resources/Fonts/"
cp -a "$ROOT/.cache/llama/llama-server" "$ROOT/.cache/llama/"*.dylib "$ROOT/.cache/llama/LICENSE" "$APP/Contents/Resources/llama/"
cp "$ROOT/.cache/runtime/vmlinux" "$ROOT/Resources/Guest/eva-firewall" "$ROOT/Resources/Guest/base-setup.sh" "$ROOT/Resources/Guest/eva-agent" "$APP/Contents/Resources/Guest/"
if [ -f "$ROOT/.cache/runtime.aar" ]; then
  cp -c "$ROOT/.cache/runtime.aar" "$APP/Contents/Resources/Guest/runtime.aar" 2>/dev/null \
    || cp "$ROOT/.cache/runtime.aar" "$APP/Contents/Resources/Guest/runtime.aar"
fi
cp -c "$ROOT/.cache/models/gemma-4-E2B-it-Q4_0.gguf" "$APP/Contents/Resources/models/gemma-4-E2B-it-Q4_0.gguf" 2>/dev/null \
  || cp "$ROOT/.cache/models/gemma-4-E2B-it-Q4_0.gguf" "$APP/Contents/Resources/models/gemma-4-E2B-it-Q4_0.gguf"
find "$BIN_DIR" -maxdepth 1 -name "*.bundle" -exec cp -R {} "$APP/Contents/Resources/" \;

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key><string>en</string>
	<key>CFBundleExecutable</key><string>Eva</string>
	<key>CFBundleIconFile</key><string>AppIcon</string>
	<key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
	<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
	<key>CFBundleName</key><string>Eva</string>
	<key>CFBundleDisplayName</key><string>Eva</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>$VERSION</string>
	<key>EvaVersionLabel</key><string>$VERSION_LABEL</string>
	<key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
	<key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
	<key>LSMinimumSystemVersion</key><string>26.0</string>
	<key>NSHighResolutionCapable</key><true/>
	<key>NSPrincipalClass</key><string>NSApplication</string>
	<key>NSSupportsAutomaticTermination</key><false/>
	<key>NSSupportsSuddenTermination</key><false/>
	<!-- Eva's own model server, Ollama or another model server on this Mac or network (plain http). -->
	<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
	<key>NSMicrophoneUsageDescription</key><string>Eva listens when you tap the microphone or Talk. Your voice is turned into text on this Mac and is not sent anywhere.</string>
	<key>NSSpeechRecognitionUsageDescription</key><string>Eva turns what you say into text on this Mac, so you can talk to her instead of typing. Nothing is sent to Apple or anyone else.</string>
	<key>NSHumanReadableCopyright</key><string>Eva — your private AI assistant.</string>
</dict>
</plist>
EOF

say "Signing (ad-hoc, virtualization entitlement, hardened runtime)"
# The model server and its libraries first: an app's signature seals what's inside it.
find "$APP/Contents/Resources/llama" -type f -name "*.dylib" -exec codesign --force --sign - --timestamp=none {} \; 2>/dev/null
# No hardened runtime for the server: its library validation would refuse the ad-hoc signed
# libraries next to it (they have no Team ID to match).
codesign --force --sign - --timestamp=none "$APP/Contents/Resources/llama/llama-server"
codesign --force --sign - --options runtime --entitlements "$ROOT/Resources/Eva.entitlements" --timestamp=none "$APP/Contents/MacOS/evactl"
codesign --force --sign - --options runtime --entitlements "$ROOT/Resources/Eva.entitlements" --timestamp=none "$APP"
codesign --verify --strict --deep "$APP"
codesign -d --entitlements - "$APP" 2>/dev/null | grep -q "com.apple.security.virtualization" || { echo "virtualization entitlement missing" >&2; exit 1; }
"$APP/Contents/Resources/llama/llama-server" --version >/dev/null 2>&1 || { echo "the bundled model server does not start" >&2; exit 1; }

if [ "$CONFIG" = "release" ]; then
  say "Packaging build/Eva.dmg"
  STAGE="$ROOT/build/dmg"
  rm -rf "$STAGE" "$ROOT/build/Eva.dmg"
  mkdir -p "$STAGE"
  cp -cR "$APP" "$STAGE/Eva.app" 2>/dev/null || cp -R "$APP" "$STAGE/Eva.app"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "Eva" -srcfolder "$STAGE" -ov -format UDZO "$ROOT/build/Eva.dmg" >/dev/null
  rm -rf "$STAGE"
fi

if [ "$INSTALL" = "1" ]; then
  say "Installing to /Applications/Eva.app"
  if pgrep -x Eva >/dev/null; then
    echo "Eva is running — quit it first (⌘Q)." >&2
    exit 1
  fi
  rm -rf /Applications/Eva.app
  cp -cR "$APP" /Applications/Eva.app 2>/dev/null || cp -R "$APP" /Applications/Eva.app
fi

say "Done: $APP ($(du -sh "$APP" | cut -f1))"
[ -f "$ROOT/build/Eva.dmg" ] && say "Installer: $ROOT/build/Eva.dmg ($(du -sh "$ROOT/build/Eva.dmg" | cut -f1))"
