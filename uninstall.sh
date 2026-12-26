#!/bin/zsh
set -eu
cd "${0:A:h}"
source ./service.sh
check_app
stop_job
rm -f "$plist" "$base/RemoteDisplaySwitch"
if [[ -d "$app" ]]; then rm -rf "$app"; fi
echo "Removed RemoteDisplaySwitch. Preferences and logs retained."
