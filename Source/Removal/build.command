#!/bin/zsh
set -eu
cd "${0:A:h}"
app="../../卸载时迹.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.tnhth.RemoveShiji</string>
<key>CFBundleName</key><string>卸载时迹</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleExecutable</key><string>RemoveShiji</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
swiftc -Osize main.swift -o "$app/Contents/MacOS/RemoveShiji"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
