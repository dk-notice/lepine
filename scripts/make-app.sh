#!/bin/sh
# Build Lepine optimized and wrap it as an ordinary Mac app: build/Lepine.app.
#
#   scripts/make-app.sh          build, then make build/Lepine.app
#   open build/Lepine.app        run it (or double-click it in Finder)
#
# Why: `swift run` starts a bare program that macOS doesn't treat as an app of its own, so tools
# that drive apps by their bundle (Claude's desktop control, for one) can't find it. A bundle also
# gets its own Dock icon and settings.
#
# The bundle holds the program (Contents/MacOS) and the renderer's resources, shaders and studio
# light (Contents/Resources/Lepine_Renderer.bundle, where SwiftPM's generated `Bundle.module`
# looks first). It is signed ad hoc, for this Mac only.
#
# Its settings (the View menu's choices) are kept under the bundle identifier below, apart from
# those of `swift run Lepine`, which uses the domain "Lepine".

cd "$(dirname "$0")/.." || exit 1
set -e

swift build -c release --product Lepine --scratch-path build/spm
products=build/spm/out/Products/Release

app=build/Lepine.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$products/Lepine" "$app/Contents/MacOS/Lepine"
cp -R "$products/Lepine_Renderer.bundle" "$app/Contents/Resources/"

cat > "$app/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>io.github.dk-notice.lepine</string>
    <key>CFBundleName</key>
    <string>Lepine</string>
    <key>CFBundleExecutable</key>
    <string>Lepine</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>27.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

codesign --force --sign - "$app" >/dev/null
echo "Made $app"
