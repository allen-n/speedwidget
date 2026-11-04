#!/bin/bash
# Build the sandboxed Mac App Store bundle build/speedwidget.app and the signed installer build/speedwidget.pkg.
# Usage: bash build-app.sh [build-number]   (default: UTC timestamp)
# Needs: appstore/AppIcon.icns + appstore/Assets.car (python3 -I appstore/make-icon.py), appstore/embedded.provisionprofile (Mac App Store profile, see appstore/asc/setup.mjs).
set -euo pipefail
cd "$(dirname "$0")"
BUILD_NUMBER="${1:-$(date -u +%Y%m%d%H%M)}"
TEAM="7D2YX5DQ6M"
BUNDLE_ID="com.franzai.speedwidget"
APP_IDENTITY="${APP_IDENTITY:-3rd Party Mac Developer Application: Franz Enzenhofer ($TEAM)}"
PKG_IDENTITY="${PKG_IDENTITY:-3rd Party Mac Developer Installer: Franz Enzenhofer ($TEAM)}"
APP="build/speedwidget.app"
PROFILE="appstore/embedded.provisionprofile"
for f in appstore/AppIcon.icns appstore/Assets.car "$PROFILE"; do [ -f "$f" ] || { echo "missing $f"; exit 1; }; done

mkdir -p build/arch
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos14.0" -framework CoreWLAN -framework ServiceManagement \
    -o "build/arch/speedwidget-$arch" Sources/*.swift
done

[ -d "$APP" ] && mv "$APP" "$HOME/.Trash/speedwidget.app.$(date +%s)"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create -output "$APP/Contents/MacOS/speedwidget" build/arch/speedwidget-arm64 build/arch/speedwidget-x86_64
sed "s/BUILD_NUMBER/$BUILD_NUMBER/" appstore/Info.plist > "$APP/Contents/Info.plist"
cp appstore/AppIcon.icns appstore/Assets.car appstore/PrivacyInfo.xcprivacy "$APP/Contents/Resources/"
cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Signing entitlements = sandbox + network from the repo, plus the identifiers the profile grants.
ENT="build/speedwidget.signing.entitlements"
cp appstore/speedwidget.entitlements "$ENT"
/usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $TEAM.$BUNDLE_ID" "$ENT"
/usr/libexec/PlistBuddy -c "Add :com.apple.developer.team-identifier string $TEAM" "$ENT"
codesign --force --timestamp --options runtime --entitlements "$ENT" --sign "$APP_IDENTITY" "$APP"
codesign --verify --strict --verbose=2 "$APP"

productbuild --component "$APP" /Applications --sign "$PKG_IDENTITY" build/speedwidget.pkg
pkgutil --check-signature build/speedwidget.pkg | head -3
echo "built $APP + build/speedwidget.pkg (build $BUILD_NUMBER)"
