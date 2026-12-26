#!/bin/zsh
set -eu
cd "${0:A:h}"
source ./service.sh
check_app
mkdir -p "$base" "$HOME/Library/LaunchAgents" "$HOME/Applications"
stage=$(mktemp -d "$base/update.XXXXXXXX")
cleanup_stage() { rm -rf "$stage"; }
trap cleanup_stage EXIT
next="$stage/RemoteDisplaySwitch.app"
contents="$next/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" "$stage/AppIcon.iconset"
cp Info.plist "$contents/"
swiftc -O main.swift Window.swift -o "$contents/MacOS/RemoteDisplaySwitch"
swift Icon.swift "$stage/AppIcon.iconset"
iconutil -c icns "$stage/AppIcon.iconset" -o "$contents/Resources/AppIcon.icns"
codesign --force --sign - "$next"
codesign --verify --strict "$next"
"$contents/MacOS/RemoteDisplaySwitch" --test
cat > "$stage/new.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>executable</string><string>--background</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
<key>LimitLoadToSessionType</key><string>Aqua</string>
<key>StandardErrorPath</key><string>log</string>
</dict></plist>
PLIST
plutil -replace ProgramArguments.0 -string "$exe" "$stage/new.plist"
plutil -replace StandardErrorPath -string "$base/events.log" "$stage/new.plist"
plutil -lint "$stage/new.plist"
inspect_job
previous=$loaded
if (( previous )) && [[ ! -f "$plist" ]]; then echo "Cannot back up launch configuration"; exit 1; fi
if [[ -f "$plist" ]]; then cp -p "$plist" "$stage/old.plist"; fi
swapped=0
rollback() {
  trap - INT TERM HUP
  echo "Update failed. Recovering from $stage" >&2
  stop_job || exit 1
  if (( swapped )); then mv "$app" "$stage/failed.app" || exit 1; fi
  if [[ -d "$stage/old.app" ]]; then mv "$stage/old.app" "$app" || exit 1; fi
  if [[ -f "$stage/old.plist" ]]; then cp -p "$stage/old.plist" "$plist" || exit 1
  else rm -f "$plist"; fi
  if (( previous )); then start_job || exit 1; fi
  echo "Previous configuration restored." >&2
  exit 1
}
trap - EXIT
stop_job
trap rollback INT TERM HUP
if [[ -d "$app" ]]; then mv "$app" "$stage/old.app" || rollback; fi
mv "$next" "$app" || rollback
swapped=1
mv "$stage/new.plist" "$plist" || rollback
start_job || rollback
trap - INT TERM HUP
rm -rf "$stage"
# Retire the legacy standalone executable only after a healthy launch.
rm -f "$base/RemoteDisplaySwitch"
echo "Installed $app"
