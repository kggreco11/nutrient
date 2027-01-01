#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
d=${1:-booted}
root=$(mktemp -d)
a="$root/ConnectionChecks.app"
trap 'rm -rf "$root"' EXIT
cat >"$root/entitlements.plist" <<'EOF'
<plist version="1.0"><dict><key>application-identifier</key><string>TESTCHECKS.com.nutrient.connectionchecks</string></dict></plist>
EOF
mkdir -p "$a"
cat > "$a/Info.plist" <<'EOF'
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.nutrient.connectionchecks</string><key>CFBundleName</key><string>ConnectionChecks</string><key>CFBundleExecutable</key><string>checks</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>CFBundleShortVersionString</key><string>1.0</string></dict></plist>
EOF
xcrun --sdk iphonesimulator swiftc -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target arm64-apple-ios17.0-simulator ios/App/App/NativeBackend.swift tests/NativeConnectionChecks.swift -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __entitlements -Xlinker "$root/entitlements.plist" -o "$a/checks"
codesign -fs - "$a"
xcrun simctl install "$d" "$a"
xcrun simctl launch --console "$d" com.nutrient.connectionchecks save | grep "Replacement checks passed"
xcrun simctl launch --console "$d" com.nutrient.connectionchecks | grep "Relaunch and chat passed"
xcrun simctl uninstall "$d" com.nutrient.connectionchecks
