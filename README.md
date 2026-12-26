# RemoteDisplaySwitch

[繁體中文](#繁體中文) · macOS · Swift · [MIT](LICENSE)

Use just your main Mac display during Chrome Remote Desktop sessions. This native macOS app suspends the second display, then restores it after you disconnect. A short reconnect within the delay keeps the second display suspended.

**Experimental.** Try it locally before relying on it away from home. It uses a private macOS display API and a Chrome power assertion that may change. Window positions may shift. This is display management, not a privacy curtain. The main display stays visible.

## Install

[Download the DMG from GitHub Releases](https://github.com/tommylauhk/RemoteDisplaySwitch/releases/latest) · macOS 13+ · Apple silicon and Intel

Drag **RemoteDisplaySwitch** to **Applications**, eject the disk image, then open the app from Applications. No Terminal required. The DMG version does not install a LaunchAgent. To start it at login, [add it to Login Items](https://support.apple.com/guide/mac-help/open-items-automatically-when-you-log-in-mh15189/mac). To remove it, quit, remove the login item if added and move the app to the Trash.

**The DMG is ad hoc signed and has not been notarized by Apple. macOS may block launch.** [Apple's safety guidance](https://support.apple.com/en-us/102445). Avoid installing both versions at once.

### Alternative installation from source

Use a Mac with two active displays in extended mode and a recent Swift toolchain. Development and simulated session tests used Apple silicon and macOS 26.7. Other hardware, built-in panels and real remote sessions still need verification.

1. Install Apple's Command Line Tools if needed with `xcode-select --install`.
2. Review the scripts, then run the following in Terminal.

```sh
git clone https://github.com/tommylauhk/RemoteDisplaySwitch.git
cd RemoteDisplaySwitch
./install.sh
```

The installer builds and locally signs `~/Applications/RemoteDisplaySwitch.app`, runs tests and starts it at login using a per-user LaunchAgent. The build is ad hoc signed and has not been notarized by Apple. Open RemoteDisplaySwitch from Spotlight, Finder or the Dock. Closing the window keeps monitoring active. Quit with ⌘Q to stop until the next launch or login. No administrator privileges or third-party display utilities are required.

## Configure

In the settings window or menu bar, choose **Language → English** or **繁體中文**. If the menu opens in Chinese, look for **語言 · Language → English**. The default follows macOS. Your choice is saved and takes effect the next time you open the menu.

1. Set the display you want to keep as your main display in macOS System Settings → Displays.
2. Turn on **Automatic switching** in the window after checking the two display names. Alternatively, click the two-display icon in the menu bar. Check **Keep main** and **Suspend**, then click **Enable for this pair**. This can switch immediately if a session is active.
3. Choose **Restore delay** (0, 5, 15, 30 or 60 seconds). The default is 15 seconds. Detection runs every two seconds and display negotiation can add time.

Only the saved display pair in its selected roles can trigger a switch. Reconfirm if macOS assigns new display IDs or you change your main display. Use **Restore and skip this session** to bring the display back immediately, or **Disable automatic switching** to forget the pair.

## Troubleshooting and removal

Check status before and during a connection. Look for `remote: Optional(true)` while connected. If detection fails, report your macOS and Chrome Remote Desktop versions without posting personal logs.

```sh
"$HOME/Applications/RemoteDisplaySwitch.app/Contents/MacOS/RemoteDisplaySwitch" --status
```

For the source installation only, to update, run `git pull --ff-only` and `./install.sh` from the checkout while disconnected. To remove, run `./uninstall.sh`. This stops the agent and removes the executable and launch configuration. Local preferences and events.log remain. To forget the pair, disable switching before removal. If a display stays dark, stop the agent and reconnect the cable.

## How it works

IOKit reports a power assertion named `Remoting session is active` from a process whose name begins with `remoting_me2me_`. This heuristic can miss sessions or match another local process. The tool uses SkyLight's private `CGSConfigureDisplayEnabled` with an app-lifetime configuration. If the symbol is missing, switching stays off. It does not capture screens or send data over the network. Display identifiers and settings stay in local preferences.

For logic tests without installing or switching displays, compile with `swiftc main.swift Window.swift -o RemoteDisplaySwitch` and run `./RemoteDisplaySwitch --test`.

Run `swiftc -D MENU_TEST main.swift Window.swift -o RemoteDisplaySwitch && ./RemoteDisplaySwitch` in a graphical session to test menus and restart preferences in an isolated domain. Run `./test-lifecycle.sh` to test rollback and removal with a temporary home and mock service manager.

To build the universal disk image from source, run `./build-dmg.sh`. The DMG and SHA-256 checksum are written to `dist/`.

## 繁體中文

透過 Chrome 遠端桌面連接 Mac 時，RemoteDisplaySwitch 會保留主螢幕，暫停副螢幕。偵測到連線中斷後，程式預設等待 15 秒再恢復雙螢幕。如果期間重新連線，程式會取消倒數。現場仍可看見主螢幕的內容，視窗位置可能會改變。

### 安裝與設定

1. [下載 DMG](https://github.com/tommylauhk/RemoteDisplaySwitch/releases/latest)，將程式拖至「應用程式」資料夾，退出磁碟映像檔後再開啟。無須使用終端機。此版本僅在本機簽署，未經 Apple 公證，macOS 可能會阻止啟動。如需自動啟動，請在「系統設定 → 一般 → 登入項目」加入程式。
2. 在 macOS「系統設定 → 顯示器」中，將兩個螢幕設為延伸顯示，並將要保留的螢幕設為主螢幕。
3. 從 Spotlight、Finder 或 Dock 開啟 RemoteDisplaySwitch。核對兩個螢幕的名稱後，開啟「自動切換」。如果已建立遠端連線，副螢幕可能會立即暫停。
4. 在「恢復延遲」中選擇 0、5、15、30 或 60 秒。程式每兩秒檢查一次連線狀態，螢幕恢復顯示可能需要額外時間。
5. 在「語言」中選擇 English、繁體中文或跟隨系統語言。關閉視窗後仍會繼續偵測。如要停止，請按 ⌘Q 結束應用程式。

### 恢復與移除

選擇「恢復雙螢幕並略過本次連線」可立即恢復副螢幕。即使程式重新啟動，仍會保留此選擇，直到確認連線中斷。更換螢幕後，請核對新組合，再選擇是否取代已儲存的組合。

如要移除 DMG 版本，請先結束程式，移除已加入的登入項目，再將程式移至垃圾桶。請避免同時安裝兩個版本。

以下僅適用於從原始碼安裝的版本。更新前請先中斷遠端連線，在專案目錄執行 `git pull --ff-only` 及 `./install.sh`。如要移除，請執行 `./uninstall.sh`。移除後會保留偏好設定和事件記錄，重新安裝時會沿用原有設定。如需清除已儲存的螢幕組合，請先關閉自動切換。若副螢幕未能恢復，請結束程式並重新連接副螢幕的訊號線。

此實驗版本採用 macOS 非公開介面，並透過 Chrome 的電源管理訊號判斷連線狀態。已在 Apple silicon 和 macOS 26.7 上使用模擬訊號測試，實際遠端連線仍待驗證。建議先在本機測試，再於外出時使用。程式不會擷取螢幕內容或透過網絡傳送資料。
