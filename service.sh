# Shared by the installer and uninstaller. Run as the current GUI user.
label=io.github.tommylauhk.RemoteDisplaySwitch
base="$HOME/Library/Application Support/RemoteDisplaySwitch"
app="$HOME/Applications/RemoteDisplaySwitch.app"
exe="$app/Contents/MacOS/RemoteDisplaySwitch"
plist="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"
job="$domain/$label"

# launchctl returns 113 when this particular service does not exist.
inspect_job() {
  local code=0
  launchctl print "$job" >/dev/null 2>&1 || code=$?
  case $code in
    0) loaded=1 ;;
    113) loaded=0 ;;
    *) echo "Cannot inspect $job ($code)" >&2; return 1 ;;
  esac
}
stop_job() {
  inspect_job || return 1
  if (( loaded )); then
    launchctl bootout "$job" || return 1
  fi
  for i in {1..30}; do
    inspect_job || return 1
    if (( !loaded )); then
      local rc=0
      pgrep -u "$(id -u)" -f "^$exe( |$)" >/dev/null || rc=$?
      if (( rc == 1 )); then return 0; fi
      if (( rc > 1 )); then echo "Process check failed" >&2; return 1; fi
    fi
    sleep 0.2
  done
  echo "Quit RemoteDisplaySwitch before continuing. Files were retained." >&2
  return 1
}
start_job() {
  launchctl bootstrap "$domain" "$plist" || return 1
  local pid
  for i in {1..20}; do
    pid=$(launchctl print "$job" | awk '/^[[:space:]]*pid = / { print $3; exit }')
    if [[ -n "$pid" ]]; then
      sleep 2
      if kill -0 "$pid" 2>/dev/null && launchctl print "$job" | grep -q "pid = $pid$"; then return 0; fi
    fi
    sleep 0.25
  done
  echo "Service did not stay running" >&2
  return 1
}
check_app() {
  if [[ -e "$app" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != "$label" ]]; then
    echo "Unexpected application at $app. Leaving it untouched." >&2
    return 1
  fi
}
