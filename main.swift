import AppKit
import Darwin
import IOKit.pwr_mgt

let kit = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
typealias Toggle = @convention(c) (CGDisplayConfigRef, UInt32, Int32) -> Int32
let symbol = dlsym(kit, "CGSConfigureDisplayEnabled")
func toggle(_ id: UInt32, _ on: Bool) -> Bool {
  guard let symbol else { return false }
  let apply = unsafeBitCast(symbol, to: Toggle.self)
  var ref: CGDisplayConfigRef?
  guard CGBeginDisplayConfiguration(&ref) == .success, let ref else { return false }
  guard apply(ref, id, on ? 1 : 0) == 0 else {
    CGCancelDisplayConfiguration(ref)
    return false
  }
  return CGCompleteDisplayConfiguration(ref, CGConfigureOption(rawValue: 0)) == .success
}

func matches(_ process: String, _ name: String) -> Bool {
  process.hasPrefix("remoting_me2me_") && name == "Remoting session is active"
}
func remote() -> Bool? {
  var p: Unmanaged<CFDictionary>?
  guard IOPMCopyAssertionsByProcess(&p) == 0,
    let rows = p?.takeRetainedValue() as? [NSNumber: [[String: Any]]]
  else { return nil }
  return rows.values.joined().contains {
    matches($0["Process Name"] as? String ?? "", $0["AssertName"] as? String ?? "")
      && ($0["AssertLevel"] as? NSNumber)?.intValue != 0
  }
}

let prefs = UserDefaults(suiteName: "io.github.tommylauhk.RemoteDisplaySwitch")!
let delays = [0, 5, 15, 30, 60]
func delay() -> Int {
  let n = prefs.object(forKey: "delay") as? Int ?? 15
  return delays.contains(n) ? n : 15
}
func key(_ id: UInt32) -> String? {
  guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
  return CFUUIDCreateString(nil, uuid) as String
}
struct Pair {
  let main: UInt32
  let other: UInt32
  let keep: String
  let hide: String
  var selected: Bool {
    prefs.string(forKey: "keep") == keep && prefs.string(forKey: "hide") == hide
  }
  func save() {
    prefs.set(keep, forKey: "keep")
    prefs.set(hide, forKey: "hide")
  }
}
func eligible(_ ids: [UInt32], _ main: UInt32, _ mirrored: Bool) -> UInt32? {
  guard ids.count == 2, ids.contains(main), !mirrored else { return nil }
  return ids.first { $0 != main }
}
func pair() -> Pair? {
  var ids = [UInt32](repeating: 0, count: 16)
  var n: UInt32 = 0
  guard CGGetActiveDisplayList(16, &ids, &n) == .success else { return nil }
  let main = CGMainDisplayID()
  let active = Array(ids.prefix(Int(n)))
  guard let other = eligible(active, main, active.contains { CGDisplayIsInMirrorSet($0) != 0 }),
    let keep = key(main), let hide = key(other), keep != hide
  else { return nil }
  return Pair(main: main, other: other, keep: keep, hide: hide)
}
func label(_ id: UInt32) -> String {
  let screen = NSScreen.screens.first {
    $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 == id
  }
  return (screen?.localizedName ?? "Display") + " (#" + String(id) + ")"
}
struct Session {
  var inSession = false
  var ended: Double?
  var bypass = false
  mutating func update(_ active: Bool?, _ now: Double, grace: Double = 15) -> Bool {
    if active == true {
      inSession = true
      ended = nil
      return !bypass
    }
    if inSession {
      if ended == nil { ended = now }
      if now - (ended ?? now) < grace { return !bypass }
    }
    inSession = false
    if active == false { bypass = false }
    return false
  }
}
func report(_ s: String) { fputs("\(Date()) \(s)\n", stderr) }
let args = CommandLine.arguments
enum Language: String, CaseIterable {
  case system, english, traditionalChinese
  static var current: Language {
    Language(rawValue: prefs.string(forKey: "language") ?? "") ?? .system
  }
  func usesChinese(_ locale: String) -> Bool {
    self == .traditionalChinese || (self == .system && locale.hasPrefix("zh"))
  }
  var title: String {
    switch self {
    case .system: return tr("Use System Language", "跟隨系統語言")
    case .english: return "English"
    case .traditionalChinese: return "繁體中文"
    }
  }
}
func tr(_ en: String, _ tc: String) -> String {
  Language.current.usesChinese(Locale.preferredLanguages.first ?? "en") ? tc : en
}
if args.contains("--test") {
  var s = Session()
  precondition(matches("remoting_me2me_host", "Remoting session is active"))
  precondition(!matches("another", "Remoting session is active"))
  precondition(!matches("remoting_me2me_host", "Chrome Remote Desktop connection active"))
  precondition(!s.update(false, 0))
  precondition(s.update(true, 1))
  precondition(s.update(false, 6))
  precondition(s.update(true, 7))
  precondition(s.update(false, 8))
  precondition(s.update(false, 22))
  precondition(!s.update(false, 23))
  precondition(s.update(true, 23))
  s.bypass = true
  precondition(!s.update(true, 25))
  precondition(!s.update(false, 26))
  precondition(!s.update(false, 41))
  precondition(s.update(true, 41))
  precondition(s.update(nil, 42))
  precondition(!s.update(nil, 57))
  precondition(eligible([1, 2], 1, false) == 2)
  precondition(eligible([1, 2], 2, false) == 1)
  precondition(eligible([1, 2], 1, true) == nil)
  precondition(eligible([1], 1, false) == nil)
  precondition(eligible([1, 2, 3], 1, false) == nil)
  precondition(eligible([1, 2], 3, false) == nil)
  precondition(s.update(true, 58))
  precondition(!s.update(false, 59, grace: 0))
  precondition(!Language.english.usesChinese("zh-HK"))
  precondition(Language.traditionalChinese.usesChinese("en-US"))
  precondition(Language.system.usesChinese("zh-TW"))
  precondition(!Language.system.usesChinese("en-GB"))
  print("Tests passed")
  exit(0)
}
if args.contains("--status") {
  print("API available:", symbol != nil, "remote:", remote() as Any, "delay:", delay())
  if let p = pair() {
    print("Keep:", label(p.main), "Suspend:", label(p.other), "Enabled:", p.selected)
  } else {
    print("No eligible display pair")
  }
  exit(0)
}
if args.contains("--enable-current-pair") {
  guard symbol != nil, remote() == false, let p = pair() else { exit(1) }
  p.save()
  print("Keep:", label(p.main), "Suspend:", label(p.other))
  exit(prefs.synchronize() ? 0 : 1)
}
guard args.count == 1 else { exit(2) }
final class Monitor: NSObject, NSMenuDelegate {
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  var session = Session()
  var disabled: Pair?
  var attempted = false
  var deadline: Double?
  var timer: Timer?
  var status = ""
  var shown: Pair?
  override init() {
    super.init()
    item.button?.image = NSImage(
      systemSymbolName: "display.2", accessibilityDescription: "RemoteDisplaySwitch")
    let menu = NSMenu()
    menu.delegate = self
    item.menu = menu
    let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.tick() }
    timer = t
    RunLoop.main.add(t, forMode: .common)
    report("Monitor started")
    tick()
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    func add(_ title: String, _ action: Selector? = nil) {
      let row = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      row.target = self
    }
    add(status)
    menu.addItem(.separator())
    shown = pair()
    if let p = disabled ?? shown {
      add(tr("Keep main · ", "保留主螢幕 · ") + label(p.main))
      add(
        tr("Suspend · ", "暫停 · ")
          + (disabled == nil
            ? label(p.other) : prefs.string(forKey: "otherName") ?? tr("Secondary", "副螢幕")))
      if disabled == nil && !p.selected && symbol != nil && deadline == nil {
        add(tr("Enable for this pair", "啟用呢組螢幕"), #selector(enable))
      }
    } else {
      add(tr("Connect two unmirrored displays", "請接駁兩個非鏡像螢幕"))
    }
    if prefs.string(forKey: "keep") != nil {
      add(tr("Disable automatic switching", "關閉自動切換"), #selector(disable))
    }
    let choice = NSMenuItem(
      title: tr("Restore delay", "恢復延遲") + " · \(delay()) s", action: nil, keyEquivalent: "")
    let sub = NSMenu()
    for d in delays {
      let option = sub.addItem(
        withTitle: "\(d) " + tr("seconds", "秒"), action: #selector(change(_:)), keyEquivalent: "")
      option.target = self
      option.tag = d
      option.state = d == delay() ? .on : .off
    }
    choice.submenu = sub
    menu.addItem(choice)
    let languages = NSMenuItem(
      title: tr("Language", "語言 · Language"), action: nil, keyEquivalent: "")
    let options = NSMenu()
    for language in Language.allCases {
      let row = options.addItem(
        withTitle: language.title, action: #selector(selectLanguage(_:)), keyEquivalent: "")
      row.target = self
      row.representedObject = language.rawValue
      row.state = language == Language.current ? .on : .off
    }
    languages.submenu = options
    menu.addItem(languages)
    menu.addItem(.separator())
    add(
      tr("Restore and skip this session", "恢復雙螢幕，今次連線暫停切換"),
      session.inSession ? #selector(restoreNow) : nil)
    add(tr("Open Displays settings…", "開啟顯示器設定…"), #selector(settings))
  }
  @objc func selectLanguage(_ sender: NSMenuItem) {
    guard let raw = sender.representedObject as? String, let language = Language(rawValue: raw)
    else { return }
    prefs.set(language.rawValue, forKey: "language")
    refreshStatus(remote())
  }
  @objc func settings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") {
      NSWorkspace.shared.open(url)
    }
  }
  @objc func change(_ sender: NSMenuItem) { prefs.set(sender.tag, forKey: "delay") }
  @objc func enable() {
    guard let p = pair(), shown?.keep == p.keep, shown?.hide == p.hide, disabled == nil else {
      return
    }
    p.save()
    attempted = false
    tick()
  }
  @objc func disable() {
    for k in ["keep", "hide", "otherName"] { prefs.removeObject(forKey: k) }
    restore()
    tick()
  }
  @objc func restoreNow() {
    session.bypass = true
    restore()
    tick()
  }
  func restore() {
    guard let p = disabled else { return }
    if CGDisplayIsActive(p.other) == 0 {
      if let current = key(p.other), current != p.hide { exit(0) }
      guard toggle(p.other, true) else {
        report("Reverting via process exit")
        exit(0)
      }
    }
    report("Restore requested")
    disabled = nil
    deadline = ProcessInfo.processInfo.systemUptime + 6
  }
  func tick() {
    let now = ProcessInfo.processInfo.systemUptime
    let active = remote()
    let wanted = session.update(active, now, grace: Double(delay()))
    if let until = deadline, now >= until {
      deadline = nil
      if pair() == nil {
        report("Check configuration after restore")
        exit(0)
      }
      report("Dual displays verified")
    }
    if let p = disabled {
      if !wanted || !p.selected || key(CGMainDisplayID()) != p.keep { restore() }
    } else if active == true && wanted && !attempted && deadline == nil && symbol != nil,
      let p = pair(), p.selected
    {
      attempted = true
      prefs.set(label(p.other), forKey: "otherName")
      if toggle(p.other, false) {
        disabled = p
        report("Secondary display suspended")
      } else {
        report("Switch failed")
      }
    }
    if !session.inSession { attempted = false }
    refreshStatus(active)
  }
  func refreshStatus(_ active: Bool?) {
    if symbol == nil {
      status = tr("Display API unavailable", "顯示器介面不可用")
    } else if deadline != nil {
      status = tr("Restoring displays", "恢復雙螢幕中")
    } else if session.bypass {
      status = tr("Skipping this session", "今次連線已暫停切換")
    } else if let p = disabled {
      status =
        active != true
        ? tr("Waiting to restore", "等候恢復雙螢幕")
        : CGDisplayIsActive(p.other) == 0
          ? tr("Remote · Main only", "遠端連線中 · 只用主螢幕") : tr("Check secondary display", "請檢查副螢幕")
    } else if active == nil {
      status = tr("Session status unavailable", "未能讀取連線狀態")
    } else if pair()?.selected != true {
      status = tr("Automatic switching inactive", "呢組螢幕未啟用自動切換")
    } else if attempted && active == true {
      status = tr("Check display configuration", "請檢查螢幕設定")
    } else {
      status = tr("Ready · Waiting for Chrome Remote Desktop", "已啟用 · 等候 Chrome 遠端連線")
    }
    item.button?.toolTip = status
  }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let monitor = Monitor()
app.run()
