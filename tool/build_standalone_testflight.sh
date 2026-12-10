#!/bin/bash
# Prepare an archive and App Store IPA without uploading or installing it.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${STANDALONE_BUILD_DIR:?Set STANDALONE_BUILD_DIR to an external build directory}"
: "${APPLE_DEVELOPMENT_TEAM:?Set APPLE_DEVELOPMENT_TEAM for signing}"
FLUTTER_BIN="${FLUTTER_BIN:-flutter}"
bundle_id="${STANDALONE_BUNDLE_ID:-com.example.baselineband.standalone}"
group_id="${STANDALONE_APP_GROUP:-group.com.example.baselineband.standalone}"
mkdir -p "$STANDALONE_BUILD_DIR"
python3 tool/prepare_standalone_source.py
python3 tool/verify_standalone_source.py
"$FLUTTER_BIN" build ios --config-only --release --no-codesign --no-pub \
  --dart-define=BASELINE_STANDALONE_BUILD=true \
  --dart-define=BASELINE_PERSONAL_BUILD=false \
  --dart-define=ENABLE_HEALTH_DATA_CONTRIBUTION=false \
  --dart-define=ENABLE_SIDELOAD_OTA=false \
  > "$STANDALONE_BUILD_DIR/configure.log" 2>&1
auth_args=()
if [[ -n "${ASC_KEY_PATH:-}" ]]; then
  : "${ASC_KEY_ID:?Set ASC_KEY_ID}"
  : "${ASC_ISSUER_ID:?Set ASC_ISSUER_ID}"
  auth_args=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
fi
xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Release \
  -destination 'generic/platform=iOS' -jobs 2 \
  -derivedDataPath "$STANDALONE_BUILD_DIR/DerivedData" \
  -archivePath "$STANDALONE_BUILD_DIR/BaselineBand.xcarchive" \
  -allowProvisioningUpdates "${auth_args[@]}" \
  "APP_BUNDLE_IDENTIFIER=$bundle_id" \
  "APP_WIDGET_BUNDLE_IDENTIFIER=$bundle_id.OpenStrapWidget" \
  "APP_GROUP_IDENTIFIER=$group_id" \
  "APPLE_DEVELOPMENT_TEAM=$APPLE_DEVELOPMENT_TEAM" \
  archive > "$STANDALONE_BUILD_DIR/archive.log" 2>&1
cat > "$STANDALONE_BUILD_DIR/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>export</string>
<key>teamID</key><string>$APPLE_DEVELOPMENT_TEAM</string>
<key>signingStyle</key><string>automatic</string>
<key>manageAppVersionAndBuildNumber</key><false/>
<key>uploadSymbols</key><true/>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$STANDALONE_BUILD_DIR/BaselineBand.xcarchive" \
  -exportPath "$STANDALONE_BUILD_DIR/Export" \
  -exportOptionsPlist "$STANDALONE_BUILD_DIR/ExportOptions.plist" \
  -allowProvisioningUpdates "${auth_args[@]}" \
  > "$STANDALONE_BUILD_DIR/export.log" 2>&1
printf 'Archive: %s\nIPA directory: %s\n' "$STANDALONE_BUILD_DIR/BaselineBand.xcarchive" "$STANDALONE_BUILD_DIR/Export"
