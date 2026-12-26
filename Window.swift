import AppKit
import SwiftUI

struct Snapshot: Equatable {
  var status = ""
  var main = ""
  var secondary = ""
  var active = false
  var suspended = false
  var selected = false
  var saved = false
  var canEnable = false
  var canRestore = false
  var retry = false
  var language = Language.current
  var seconds = delay()
}
final class DashboardModel: ObservableObject {
  @Published var value = Snapshot()
}

struct ScreenTile: View {
  let name: String
  let caption: String
  let primary: Bool
  let suspended: Bool
  var body: some View {
    VStack(spacing: 8) {
      ZStack {
        RoundedRectangle(cornerRadius: 9)
          .fill(
            LinearGradient(
              colors: suspended
                ? [.gray.opacity(0.45), .gray.opacity(0.7)]
                : primary
                  ? [
                    Color(red: 0.19, green: 0.75, blue: 0.83),
                    Color(red: 0.09, green: 0.27, blue: 0.65),
                  ]
                  : [
                    Color(red: 0.47, green: 0.62, blue: 0.95),
                    Color(red: 0.29, green: 0.23, blue: 0.63),
                  ],
              startPoint: .topLeading, endPoint: .bottomTrailing))
        Image(systemName: suspended ? "moon.fill" : primary ? "desktopcomputer" : "display.2")
          .font(.system(size: 25, weight: .medium)).foregroundColor(.white)
      }.frame(width: 106, height: 64)
      Text(name).font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(.middle)
        .help(name)
      Text(caption).font(.callout).foregroundColor(.secondary)
    }.frame(maxWidth: .infinity).padding(.vertical, 16).padding(.horizontal, 8)
      .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
      .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.09)))
  }
}
struct Dashboard: View {
  @ObservedObject var model: DashboardModel
  let owner: Monitor
  var v: Snapshot { model.value }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(spacing: 12) {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 54, height: 54)
        VStack(alignment: .leading, spacing: 5) {
          Text("RemoteDisplaySwitch").font(.system(size: 22, weight: .bold))
          HStack(spacing: 6) {
            Circle().fill(v.active ? Color.green : Color.secondary).frame(width: 7, height: 7)
            Text(v.status).font(.callout).foregroundColor(.secondary)
          }
        }
        Spacer()
      }
      HStack(spacing: 12) {
        ScreenTile(
          name: v.main, caption: tr("Keep main display", "保留主螢幕"), primary: true, suspended: false)
        ScreenTile(
          name: v.secondary,
          caption: v.suspended ? tr("Suspended", "已暫停") : tr("Suspend when remote", "遠端連線時暫停"),
          primary: false, suspended: v.suspended)
      }
      VStack(spacing: 12) {
        HStack {
          Text(tr("Automatic switching", "自動切換")).fontWeight(.medium)
          Spacer()
          if v.saved && !v.selected {
            Button(tr("Forget saved pair", "移除已儲存的組合")) { owner.disable() }
          }
          if !v.selected && v.saved && v.canEnable {
            Button(tr("Replace saved pair", "取代已儲存的組合")) { owner.enableFromWindow() }
          } else {
            Toggle(
              "",
              isOn: Binding(
                get: { v.selected },
                set: { on in
                  if on { owner.enableFromWindow() } else { owner.disable() }
                })
            ).labelsHidden().toggleStyle(.switch).disabled(!v.selected && !v.canEnable)
              .accessibilityLabel(tr("Automatic switching", "自動切換"))
          }
        }
        Divider()
        HStack {
          Text(tr("Restore delay", "恢復延遲"))
          Spacer()
          Picker("", selection: Binding(get: { v.seconds }, set: { owner.setDelay($0) })) {
            ForEach(delays, id: \.self) { d in Text("\(d) " + tr("seconds", "秒")).tag(d) }
          }.id(v.language).labelsHidden().frame(width: 160).accessibilityLabel(
            tr("Restore delay", "恢復延遲"))
        }
        Divider()
        HStack {
          Text(tr("Language", "語言 · Language"))
          Spacer()
          Picker("", selection: Binding(get: { v.language }, set: { owner.setLanguage($0) })) {
            ForEach(Language.allCases, id: \.self) { l in Text(l.title).tag(l) }
          }.id(v.language).labelsHidden().frame(width: 160).accessibilityLabel("Language")
        }
      }.padding(16).background(
        Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
      HStack {
        Button(tr("Display settings…", "顯示器設定…")) { owner.settings() }
        Spacer()
        Button(
          v.retry
            ? tr("Retry restore", "重試恢復") : tr("Restore and skip this session", "恢復雙螢幕並略過本次連線")
        ) { owner.restoreNow() }
        .disabled(!v.canRestore).buttonStyle(.borderedProminent)
      }
      Text(
        tr(
          "Close this window to keep monitoring. Quit the app to stop.", "關閉視窗後仍會繼續偵測。若要停止，請結束應用程式。"
        )
      )
      .font(.caption).foregroundColor(.secondary)
    }.padding(24).frame(width: 540)
  }
}

extension Monitor: NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    let main = NSMenu()
    let root = main.addItem(withTitle: "RemoteDisplaySwitch", action: nil, keyEquivalent: "")
    root.submenu = NSMenu()
    NSApp.mainMenu = main
    configureCommands()
    if !args.contains("--background") { openWindow() }
  }
  func configureCommands() {
    guard let menu = NSApp.mainMenu?.items.first?.submenu else { return }
    menu.removeAllItems()
    menu.addItem(
      withTitle: tr("Show window", "顯示視窗"), action: #selector(openWindow), keyEquivalent: ","
    ).target = self
    menu.addItem(
      withTitle: tr("Close window", "關閉視窗"), action: #selector(NSWindow.performClose(_:)),
      keyEquivalent: "w")
    menu.addItem(.separator())
    menu.addItem(
      withTitle: tr("Quit RemoteDisplaySwitch", "結束 RemoteDisplaySwitch"),
      action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    openWindow()
    return true
  }
  @objc func openWindow() {
    if panel == nil {
      let view = NSHostingView(rootView: Dashboard(model: model, owner: self))
      let win = NSWindow(
        contentRect: NSRect(origin: .zero, size: view.fittingSize),
        styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
      win.title = "RemoteDisplaySwitch"
      win.contentView = view
      win.isReleasedWhenClosed = false
      win.center()
      panel = win
    }
    panel?.deminiaturize(nil)
    panel?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
  func enableFromWindow() {
    guard let current = pair(), windowPair?.restored(by: current) == true else {
      tick()
      return
    }
    shown = current
    enable()
  }
  func updateWindow(_ active: Bool?) {
    let current = pair()
    windowPair = current
    let p = canReplaceMissing ? current : disabled ?? restoring ?? current
    let state = Snapshot(
      status: status, main: p.map { label($0.main) } ?? label(CGMainDisplayID()),
      secondary: p.map {
        (disabled != nil || restoring != nil) && !canReplaceMissing
          ? prefs.string(forKey: "otherName") ?? tr("Secondary", "副螢幕") : label($0.other)
      } ?? tr("No eligible display", "沒有可用的副螢幕"),
      active: active == true,
      suspended: canReplaceMissing
        ? false : (disabled ?? restoring).map { CGDisplayIsActive($0.other) == 0 } ?? false,
      selected: p?.selected == true, saved: prefs.string(forKey: "keep") != nil,
      canEnable: current != nil && symbol != nil && disabled == nil
        && (recovery == nil || canReplaceMissing),
      canRestore: canRestore, retry: needsHelp, language: Language.current, seconds: delay()
    )
    if state != model.value { model.value = state }
  }
}
