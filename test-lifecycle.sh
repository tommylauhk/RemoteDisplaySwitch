#!/bin/zsh
# Exercise the real file operations with a temporary home and simulated launchd.
set -eu
cd "${0:A:h}"
temp_home=$(mktemp -d "${TMPDIR:-/tmp}/display-test.XXXXXXXX")
export HOME="$temp_home"
trap 'rm -rf "$temp_home"' EXIT
export TEST_PID=$$
export PATH="$HOME/bin:$PATH"
mkdir "$HOME/bin"
cat > "$HOME/bin/launchctl" <<'STUB'
#!/bin/zsh
case $1 in
 print) [[ -f "$HOME/loaded" ]] || exit 113; echo "pid = $TEST_PID";;
 bootout) [[ -f "$HOME/refuse" ]] && exit 5; rm -f "$HOME/loaded";;
 bootstrap) if [[ -f "$HOME/fail" ]]; then rm "$HOME/fail"; exit 5; fi; touch "$HOME/loaded";;
 *) exit 1;;
esac
STUB
cat > "$HOME/bin/swiftc" <<'STUB'
#!/bin/zsh
printf '#!/bin/zsh\nexit 0\n' > "${@[-1]}"
chmod +x "${@[-1]}"
STUB
for cmd in swift iconutil codesign; do ln -s /usr/bin/true "$HOME/bin/$cmd"; done
ln -s /usr/bin/false "$HOME/bin/pgrep"
chmod +x "$HOME/bin/"{launchctl,swiftc}
source ./service.sh
./install.sh
touch "$app/old-marker" "$HOME/fail"
if ./install.sh; then exit 1; fi
[[ -f "$HOME/loaded" && -f "$app/old-marker" && -f "$plist" ]] || exit 1
touch "$HOME/refuse"
if ./uninstall.sh; then exit 1; fi
[[ -f "$exe" && -f "$plist" ]] || exit 1
rm "$HOME/refuse"
./uninstall.sh
[[ ! -e "$app" && ! -e "$plist" && ! -e "$HOME/loaded" ]] || exit 1
echo "Lifecycle tests passed"
