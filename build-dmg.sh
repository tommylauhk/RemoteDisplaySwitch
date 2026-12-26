#!/bin/zsh
# Build a universal, locally signed disk image on macOS with Xcode tools.
set -eu
cd "${0:A:h}"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
out=${1:-"$PWD/dist"}
mkdir -p "$out"
image="$out/RemoteDisplaySwitch-$version-universal.dmg"
[[ ! -e "$image" ]] || { echo "Already exists: $image"; exit 1; }
stage=$(mktemp -d "${TMPDIR:-/tmp}/rds-build.XXXXXXXX")
cleanup() { rm -rf "$stage"; }
trap cleanup EXIT
root="$stage/image"
app="$root/RemoteDisplaySwitch.app"
contents="$app/Contents"
bin="$contents/MacOS/RemoteDisplaySwitch"
mkdir -p "$contents/MacOS" "$contents/Resources" "$stage/AppIcon.iconset"
cp Info.plist "$contents/"
cp LICENSE "$contents/Resources/LICENSE.txt"
for cpu in arm64 x86_64; do
  swiftc -O -target "$cpu-apple-macosx13.0" main.swift Window.swift -o "$stage/$cpu"
done
lipo -create "$stage/arm64" "$stage/x86_64" -output "$bin"
archs=$(lipo -archs "$bin")
[[ "$archs" == "x86_64 arm64" || "$archs" == "arm64 x86_64" ]] || exit 1
swift Icon.swift "$stage/AppIcon.iconset"
iconutil -c icns "$stage/AppIcon.iconset" -o "$contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
codesign --verify --strict --all-architectures "$app"
"$bin" --test
ln -s /Applications "$root/Applications"
cp Install.txt "$root/Install.txt"
hdiutil create -volname "RemoteDisplaySwitch" -fs HFS+ -format UDZO -srcfolder "$root" "$image"
hdiutil verify "$image"
(cd "$out" && shasum -a 256 "${image:t}" > "${image:t}.sha256")
