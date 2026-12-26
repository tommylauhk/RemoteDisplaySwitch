#!/bin/zsh
set -eu
cd "${0:A:h}"
label=io.github.tommylauhk.RemoteDisplaySwitch
base="$HOME/Library/Application Support/RemoteDisplaySwitch"
plist="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"
mkdir -p "$base" "$HOME/Library/LaunchAgents"
swiftc -O main.swift -o "$base/RemoteDisplaySwitch.new"
"$base/RemoteDisplaySwitch.new" --test
launchctl bootout "$domain/$label" 2>/dev/null || true
mv "$base/RemoteDisplaySwitch.new" "$base/RemoteDisplaySwitch"
cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>$base/RemoteDisplaySwitch</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><true/>
<key>LimitLoadToSessionType</key><string>Aqua</string>
<key>StandardErrorPath</key><string>$base/events.log</string>
</dict></plist>
PLIST
plutil -lint "$plist"
launchctl bootstrap "$domain" "$plist"
