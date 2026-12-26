#!/bin/zsh
set -eu
label=io.github.tommylauhk.RemoteDisplaySwitch
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$label.plist" "$HOME/Library/Application Support/RemoteDisplaySwitch/RemoteDisplaySwitch"
