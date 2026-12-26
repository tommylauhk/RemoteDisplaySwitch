# RemoteDisplaySwitch

[繁體中文](#繁體中文) · macOS · Swift · [MIT](LICENSE)

Use just your main Mac display during Chrome Remote Desktop sessions. This menu bar utility suspends the second display, then restores it after you disconnect. A short reconnect within the delay keeps the second display suspended.

**Experimental.** Try it locally before relying on it away from home. It uses a private macOS display API and a Chrome power assertion that may change. Window positions may shift. This is display management, not a privacy curtain. The main display stays visible.

## Install

Use a Mac with two active displays in extended mode and a recent Swift toolchain. Development and simulated session tests used Apple silicon and macOS 26.7. Other hardware, built-in panels and real remote sessions still need verification.

1. Install Apple's Command Line Tools if needed with `xcode-select --install`.
2. Review the scripts, then run the following in Terminal.

```sh
git clone https://github.com/tommylauhk/RemoteDisplaySwitch.git
cd RemoteDisplaySwitch
./install.sh
```

The installer compiles the tool, runs tests and starts a per-user LaunchAgent at login. No administrator privileges or third-party display utilities are required.

## Configure

Choose **Language → English** or **繁體中文** from the menu bar. If the menu opens in Chinese, look for **語言 · Language → English**. The default follows macOS. Your choice is saved and takes effect the next time you open the menu.

1. Set the display you want to keep as your main display in macOS System Settings → Displays.
2. Click the two-display icon in the menu bar. Check **Keep main** and **Suspend**, then click **Enable for this pair**. This can switch immediately if a session is active.
3. Choose **Restore delay** (0, 5, 15, 30 or 60 seconds). The default is 15 seconds. Detection runs every two seconds and display negotiation can add time.

Only the saved display pair in its selected roles can trigger a switch. Reconfirm if macOS assigns new display IDs or you change your main display. Use **Restore and skip this session** to bring the display back immediately, or **Disable automatic switching** to forget the pair.

## Troubleshooting and removal

Check status before and during a connection. Look for `remote: Optional(true)` while connected. If detection fails, report your macOS and Chrome Remote Desktop versions without posting personal logs.

```sh
"$HOME/Library/Application Support/RemoteDisplaySwitch/RemoteDisplaySwitch" --status
```

To update, run `git pull --ff-only` and `./install.sh` from the checkout while disconnected. To remove, run `./uninstall.sh`. This stops the agent and removes the executable and launch configuration. Local preferences and events.log remain. To forget the pair, disable switching before removal. If a display stays dark, stop the agent and reconnect the cable.

## How it works

IOKit reports a power assertion named `Remoting session is active` from a process whose name begins with `remoting_me2me_`. This heuristic can miss sessions or match another local process. The tool uses SkyLight's private `CGSConfigureDisplayEnabled` with an app-lifetime configuration. If the symbol is missing, switching stays off. It does not capture screens or send data over the network. Display identifiers and settings stay in local preferences.

For logic tests without installing or switching displays, compile with `swiftc main.swift -o RemoteDisplaySwitch` and run `./RemoteDisplaySwitch --test`.

## 繁體中文

用 Chrome 遠端桌面連入 Mac 時，自動暫停副螢幕，保留主螢幕。斷線後預設等 15 秒再恢復，期間重連會取消倒數。主螢幕喺現場仍然睇到，視窗位置亦可能改變。

撳選單列圖示，喺「語言 · Language」揀 English、繁體中文或者跟隨系統語言。重新打開選單就會見到新語言，唔使重啟。

1. 準備兩個延伸顯示器，喺 macOS「系統設定 → 顯示器」將想保留嗰個設為主螢幕。
2. 按上面 Install 步驟下載同安裝。程式會喺登入後自動啟動，首次安裝預設關閉切換。
3. 撳選單列嘅雙螢幕圖示，核對「保留主螢幕」同「暫停」，再揀「啟用呢組螢幕」。可設定等 0、5、15、30 或 60 秒先恢復。
4. 想即刻開返副屏，可以揀「恢復雙螢幕，今次連線暫停切換」。想移除就喺專案目錄執行 `./uninstall.sh`。

呢個係實驗版本，使用 macOS 非公開介面。已喺 Apple silicon、macOS 26.7 用模擬訊號測試，實際遠端連線仍待驗證。建議出門前先喺本機試一次。萬一副屏無法恢復，可移除程式再重新插拔副屏訊號線。
