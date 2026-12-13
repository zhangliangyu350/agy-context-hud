#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="${ROOT}/AgyContextHUD.app"
MACOS_DIR="${APP_DIR}/Contents/MacOS"
BIN="${MACOS_DIR}/AgyContextHUD"

mkdir -p "${MACOS_DIR}"

ARCH="$(uname -m)"

swiftc -O -swift-version 5 \
  -target "${ARCH}-apple-macosx14.0" \
  -framework Cocoa \
  -framework SwiftUI \
  "${ROOT}/Sources/TranscriptAnalyzer.swift" \
  "${ROOT}/Sources/main.swift" \
  -o "${BIN}"

cat > "${APP_DIR}/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>AgyContextHUD</string>
  <key>CFBundleIdentifier</key>
  <string>local.agy.context-hud</string>
  <key>CFBundleName</key>
  <string>AgyContextHUD</string>
  <key>CFBundleDisplayName</key>
  <string>AGY Context HUD</string>
  <key>CFBundleVersion</key>
  <string>2.0.0</string>
  <key>CFBundleShortVersionString</key>
  <string>2.0.0</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSUIElement</key>
  <true/>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

echo "Built: ${APP_DIR}"
