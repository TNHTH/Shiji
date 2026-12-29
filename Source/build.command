#!/bin/zsh
set -eu
cd "${0:A:h}"
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
app="$dir/时迹.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$dir/Clock.iconset"
cp Info.plist "$app/Contents/"
cp Icon.swift.txt "$dir/Icon.swift"
swift "$dir/Icon.swift" "$dir/full.png"
for n in 16 32 128 256 512; do
    sips -z $n $n "$dir/full.png" --out "$dir/Clock.iconset/icon_${n}x${n}.png" >/dev/null
    sips -z $((n*2)) $((n*2)) "$dir/full.png" --out "$dir/Clock.iconset/icon_${n}x${n}@2x.png" >/dev/null
done
iconutil -c icns "$dir/Clock.iconset" -o "$app/Contents/Resources/Clock.icns"
if command -v python3 >/dev/null; then python3 PackIcon.py "$app/Contents/Resources/Clock.icns"; fi
cp Codec/{LICENSE.md,README.ijg,Notice.txt} "$app/Contents/Resources/"
swiftc -I Codec -Xlinker -dead_strip -Osize -whole-module-optimization -target arm64-apple-macos27.0 *.swift Codec/libturbojpeg.a -o "$app/Contents/MacOS/Shiji"
strip -x "$app/Contents/MacOS/Shiji"
codesign --force --sign - --identifier local.tnhth.Shiji "$app"
codesign --verify --strict "$app"
dest="${1:-$PWD/build}"
mkdir -p "$dest"
ditto "$app" "$dest/时迹.app"
echo "$dest/时迹.app"
