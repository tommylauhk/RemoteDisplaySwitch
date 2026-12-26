import AppKit
import Darwin
import IOKit.pwr_mgt

let kit = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
typealias ToggleFunction = @convention(c) (CGDisplayConfigRef, UInt32, Int32) -> Int32
let symbol = dlsym(kit, "CGSConfigureDisplayEnabled")
func toggle(_ id: UInt32, _ on: Bool) -> Bool {
  guard let symbol else { return false }
  let apply = unsafeBitCast(symbol, to: ToggleFunction.self)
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
func validLevel(_ value: Any?) -> Bool {
  guard let level = value as? NSNumber, CFGetTypeID(level) != CFBooleanGetTypeID() else {
    return false
  }
  return level.doubleValue > 0
}
func remote() -> Bool? {
  var p: Unmanaged<CFDictionary>?
  guard IOPMCopyAssertionsByProcess(&p) == 0,
    let rows = p?.takeRetainedValue() as? [NSNumber: [[String: Any]]]
  else { return nil }
  return rows.values.joined().contains {
    matches($0["Process Name"] as? String ?? "", $0["AssertName"] as? String ?? "")
      && validLevel($0["AssertLevel"])
  }
}

#if MENU_TEST
  let suite = "RemoteDisplaySwitch.Tests." + UUID().uuidString
#else
  let suite = "io.github.tommylauhk.RemoteDisplaySwitch"
#endif
let prefs =
  Bundle.main.bundleIdentifier == suite ? UserDefaults.standard : UserDefaults(suiteName: suite)!
let delays = [0, 5, 15, 30, 60]
func delay() -> Int {
  let n = prefs.object(forKey: "delay") as? Int ?? 15
  return delays.contains(n) ? n : 15
}
func key(_ id: UInt32) -> String? {
  guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
  return CFUUIDCreateString(nil, uuid) as String
}
struct Hardware: Codable, Equatable {
  let vendor: UInt32
  let model: UInt32
  let serial: UInt32
  init(_ id: UInt32) {
    vendor = CGDisplayVendorNumber(id)
    model = CGDisplayModelNumber(id)
    serial = CGDisplaySerialNumber(id)
  }
  func matches(_ other: Hardware) -> Bool {
    vendor != 0 && model != 0 && vendor == other.vendor && model == other.model
      && (serial == 0 || other.serial == 0 || serial == other.serial)
  }
}
struct Pair: Codable {
  let main: UInt32
  let other: UInt32
  let keep: String
  let hide: String
  var hardware: Hardware? = nil
  var selected: Bool {
    prefs.string(forKey: "keep") == keep && prefs.string(forKey: "hide") == hide
  }
  func restored(by current: Pair?) -> Bool {
    current?.keep == keep && current?.hide == hide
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
func activeIDs() -> [UInt32]? {
  var ids = [UInt32](repeating: 0, count: 16)
  var n: UInt32 = 0
  guard CGGetActiveDisplayList(16, &ids, &n) == .success else { return nil }
  return Array(ids.prefix(Int(n)))
}
func pair() -> Pair? {
  guard let active = activeIDs() else { return nil }
  let main = CGMainDisplayID()
  guard let other = eligible(active, main, active.contains { CGDisplayIsInMirrorSet($0) != 0 }),
    let keep = key(main), let hide = key(other), keep != hide
  else { return nil }
  return Pair(main: main, other: other, keep: keep, hide: hide, hardware: Hardware(other))
}
func label(_ id: UInt32) -> String {
  let screen = NSScreen.screens.first {
    $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 == id
  }
  return (screen?.localizedName ?? "Display") + " (#" + String(id) + ")"
}
struct Attempts {
  var count = 0
  var next: Double = 0
  mutating func begin(_ now: Double) -> Bool {
    guard count < 3, now >= next else { return false }
    count += 1
    next = now + 4
    return true
  }
}
// A restore is complete when the original secondary is active, even after a
// display ID change or when additional displays are connected.
struct Recovery {
  let original: Pair
  var tries = 0
  var next: Double = 0
  var needsHelp = false
  enum Step: Equatable { case complete, wait, enable, prompt }
  mutating func step(
    now: Double, active: [String]?, identity: String?, hardwareMatches: Bool = false
  ) -> Step {
    if active?.contains(original.hide) == true { return .complete }
    guard !needsHelp, now >= next else { return .wait }
    if tries >= 3 || (identity != nil && identity != original.hide) {
      needsHelp = true
      return .prompt
    }
    tries += 1
    next = now + 6
    // macOS can hide the UUID while a display is suspended. Only enable the
    // original ID when its hardware still matches, then verify the active UUID.
    guard active != nil, identity == original.hide || (identity == nil && hardwareMatches) else {
      return .wait
    }
    return .enable
  }
}
struct Session {
  var canSkip: Bool { inSession && !bypass }
  var inSession = false
  var ended: Double?
  var bypass = false
  var confirmedOff: Double?
  init(skipping: Bool = false) {
    bypass = skipping
    inSession = skipping
  }
  mutating func update(_ active: Bool?, _ now: Double, grace: Double = 15) -> Bool {
    // Unknown samples may trigger a safe restore, but never clear a manual override.
    if bypass {
      if active == false {
        if confirmedOff == nil { confirmedOff = now }
        if now - (confirmedOff ?? now) >= grace {
          bypass = false
          inSession = false
          ended = nil
        }
      } else {
        confirmedOff = nil
      }
      return false
    }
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
  precondition(
    validLevel(255) && !validLevel(0) && !validLevel(nil) && !validLevel("255") && !validLevel(true)
  )
  let original = Pair(main: 1, other: 2, keep: "A", hide: "B")
  precondition(!original.restored(by: nil))
  precondition(!original.restored(by: Pair(main: 1, other: 2, keep: "A", hide: "C")))
  precondition(original.restored(by: Pair(main: 3, other: 4, keep: "A", hide: "B")))
  var offline = Recovery(original: original)
  precondition(offline.step(now: 0, active: ["A"], identity: nil, hardwareMatches: true) == .enable)
  precondition(offline.step(now: 6, active: ["A"], identity: "C", hardwareMatches: true) == .prompt)
  var lost = Recovery(original: original)
  precondition(lost.step(now: 0, active: nil, identity: "B") == .wait)
  precondition(lost.step(now: 6, active: ["A"], identity: "B") == .enable)
  var recovery = Recovery(original: original)
  precondition(recovery.step(now: 0, active: ["A"], identity: "B") == .enable)
  precondition(recovery.step(now: 2, active: ["A"], identity: "B") == .wait)
  precondition(recovery.step(now: 6, active: ["A", "C"], identity: "B") == .enable)
  precondition(recovery.step(now: 8, active: ["A", "C", "B"], identity: nil) == .complete)
  var missing = Recovery(original: original)
  for time in [0.0, 6, 12] {
    precondition(missing.step(now: time, active: ["A"], identity: nil) == .wait)
  }
  precondition(missing.step(now: 18, active: ["A"], identity: nil) == .prompt)
  precondition(missing.step(now: 20, active: ["A"], identity: nil) == .wait)
  precondition(missing.step(now: 24, active: ["B"], identity: nil) == .complete)
  var replaced = Recovery(original: original)
  precondition(replaced.step(now: 0, active: ["A", "C"], identity: "C") == .prompt)
  var retry = Attempts()
  precondition(
    retry.begin(0) && !retry.begin(2) && retry.begin(4) && retry.begin(8) && !retry.begin(20))
  var restart = Session(skipping: true)
  precondition(!restart.update(true, 0) && !restart.update(false, 1))
  precondition(!restart.update(nil, 18) && !restart.update(true, 20) && restart.bypass)
  precondition(!restart.update(false, 21) && !restart.update(false, 36) && !restart.bypass)
  precondition(restart.update(true, 37))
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
  print(
    "Active displays:", activeIDs()?.count.description ?? "unknown", "Saved pair:",
    prefs.string(forKey: "keep") != nil)
  let pid = Int32(prefs.integer(forKey: "monitorPID"))
  if pid > 0 && kill(pid, 0) == 0 {
    print("Monitor (last reported):", prefs.string(forKey: "monitorState") ?? "unknown")
  } else {
    print("Monitor status unavailable")
  }
  if let p = pair() {
    print("Keep:", label(p.main), "Suspend:", label(p.other), "Enabled:", p.selected)
  } else {
    print("Two active extended displays: no")
  }
  exit(0)
}
if args.contains("--enable-current-pair") {
  guard symbol != nil, remote() == false, let p = pair() else { exit(1) }
  p.save()
  print("Keep:", label(p.main), "Suspend:", label(p.other))
  exit(prefs.synchronize() ? 0 : 1)
}

final class Monitor: NSObject, NSMenuDelegate {
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  var session = Session(skipping: prefs.bool(forKey: "skipSession"))
  var disabled: Pair?
  var attempts = Attempts()
  var recovery: Recovery?
  var restoring: Pair? { recovery?.original }
  var needsHelp: Bool { recovery?.needsHelp == true }
  var canReplaceMissing: Bool { needsHelp && pair()?.selected == false }
  var canRestore: Bool { needsHelp || (session.canSkip && recovery == nil) }
  var restoreTitle: String {
    needsHelp ? tr("Retry restore", "重試恢復") : tr("Restore and skip this session", "恢復雙螢幕並略過本次連線")
  }
  var timer: Timer?
  var status = ""
  var shown: Pair?
  var windowPair: Pair?
  var panel: NSWindow?
  let model = DashboardModel()
  override init() {
    super.init()
    #if !MENU_TEST
      if let data = prefs.data(forKey: "pendingSecondary"),
        let saved = try? JSONDecoder().decode(Pair.self, from: data)
      {
        if saved.selected && remote() == true && key(CGMainDisplayID()) == saved.keep
          && !session.bypass && CGDisplayIsActive(saved.other) == 0
        {
          disabled = saved
        } else {
          recovery = Recovery(original: saved)
        }
      }
      prefs.set(Int(getpid()), forKey: "monitorPID")
      prefs.removeObject(forKey: "monitorState")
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
    #endif
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    func add(_ title: String, _ action: Selector? = nil) {
      let row = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      row.target = self
    }
    add(tr("Show window…", "顯示視窗…"), #selector(openWindow))
    add(status)
    menu.addItem(.separator())
    #if !MENU_TEST
      shown = pair()
    #endif
    let saved = prefs.string(forKey: "keep") != nil
    if let p = (canReplaceMissing ? shown : disabled ?? restoring ?? shown) {
      add(tr("Keep main · ", "保留主螢幕 · ") + label(p.main))
      add(
        tr("Suspend · ", "暫停 · ")
          + ((disabled == nil && restoring == nil) || canReplaceMissing
            ? label(p.other) : prefs.string(forKey: "otherName") ?? tr("Secondary", "副螢幕")))
      if disabled == nil && !p.selected && symbol != nil && (recovery == nil || canReplaceMissing) {
        add(
          saved
            ? tr("Replace saved pair with these displays", "以目前的螢幕取代已儲存的組合")
            : tr("Enable for this pair", "啟用此螢幕組合"), #selector(enable))
      }
    } else {
      add(tr("Connect two unmirrored displays", "請連接兩個螢幕並關閉鏡像顯示"))
    }
    if saved {
      add(
        (canReplaceMissing ? shown : disabled ?? restoring ?? shown)?.selected == true
          ? tr("Disable automatic switching", "關閉自動切換") : tr("Forget saved pair", "移除已儲存的螢幕組合"),
        #selector(disable))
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
      restoreTitle,
      canRestore ? #selector(restoreNow) : nil)
    add(tr("Open Displays settings…", "開啟顯示器設定…"), #selector(settings))
  }
  @objc func selectLanguage(_ sender: NSMenuItem) {
    guard let raw = sender.representedObject as? String, let language = Language(rawValue: raw)
    else { return }
    setLanguage(language)
  }
  func setLanguage(_ language: Language) {
    prefs.set(language.rawValue, forKey: "language")
    configureCommands()
    refreshStatus(remote())
  }
  @objc func settings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") {
      NSWorkspace.shared.open(url)
    }
  }
  @objc func change(_ sender: NSMenuItem) { setDelay(sender.tag) }
  func setDelay(_ d: Int) {
    prefs.set(d, forKey: "delay")
    refreshStatus(remote())
  }
  @objc func enable() {
    guard let p = pair(), shown?.keep == p.keep, shown?.hide == p.hide, disabled == nil,
      recovery == nil || canReplaceMissing
    else {
      return
    }
    recovery = nil
    prefs.removeObject(forKey: "pendingSecondary")
    p.save()
    attempts = Attempts()
    tick()
  }
  @objc func disable() {
    for k in ["keep", "hide", "otherName"] { prefs.removeObject(forKey: k) }
    restore()
    tick()
  }
  @objc func restoreNow() {
    guard canRestore else { return }
    if needsHelp, let original = restoring {
      recovery = Recovery(original: original)
      tick()
      return
    }
    persistSkip()
    restore()
    tick()
  }
  func persistSkip() {
    session.bypass = true
    session.confirmedOff = nil
    prefs.set(true, forKey: "skipSession")
    if !prefs.synchronize() { report("Could not persist session override") }
  }
  func restore() {
    guard let p = disabled else { return }
    disabled = nil
    recovery = Recovery(original: p)
    report("Restore requested")
  }
  func checkRestore(_ now: Double) {
    guard let original = restoring else { return }
    let active = activeIDs()?.compactMap(key)
    let id = original.other
    let hardwareMatches = original.hardware?.matches(Hardware(id)) == true
    switch recovery?.step(
      now: now, active: active, identity: key(id), hardwareMatches: hardwareMatches)
    {
    case .complete:
      recovery = nil
      prefs.removeObject(forKey: "pendingSecondary")
      report("Original secondary display active")
    case .enable:
      let current = key(id)
      if CGDisplayIsActive(id) == 0
        && (current == original.hide || (current == nil && hardwareMatches))
      {
        if !toggle(id, true) { report("Restore request failed") }
      }
    case .prompt:
      report("Recovery pending. Monitoring remains active.")
      if session.inSession && !session.bypass { persistSkip() }
      #if !MENU_TEST
        openWindow()
      #endif
    default: break
    }
  }
  func requestSuspend(_ p: Pair, now: Double) {
    guard p.selected, attempts.begin(now) else { return }
    prefs.set(label(p.other), forKey: "otherName")
    if toggle(p.other, false) {
      disabled = p
      prefs.set(try? JSONEncoder().encode(p), forKey: "pendingSecondary")
      prefs.synchronize()
      report("Suspension requested")
    } else {
      report("Switch failed")
    }
  }
  func tick() {
    let now = ProcessInfo.processInfo.systemUptime
    let active = remote()
    let wasSkipping = session.bypass
    let wanted = session.update(active, now, grace: Double(delay()))
    if wasSkipping && !session.bypass {
      prefs.removeObject(forKey: "skipSession")
      prefs.synchronize()
    }
    if let p = disabled {
      if !wanted || !p.selected || key(CGMainDisplayID()) != p.keep {
        restore()
      } else if active == true, now >= attempts.next, let current = pair(), p.restored(by: current)
      {
        // The OS accepted the request, but the secondary is active again.
        disabled = nil
        prefs.removeObject(forKey: "pendingSecondary")
        requestSuspend(current, now: now)
      }
    } else if active == true && wanted && recovery == nil && symbol != nil, let p = pair() {
      requestSuspend(p, now: now)
    }
    checkRestore(now)
    if !session.inSession { attempts = Attempts() }
    refreshStatus(active)
  }
  func refreshStatus(_ active: Bool?) {
    if symbol == nil {
      status = tr("Display API unavailable", "顯示器介面不可用")
    } else if needsHelp {
      status = tr("Reconnect the secondary display, then retry", "請重新連接副螢幕，然後重試")
    } else if recovery != nil {
      status = tr("Restoring displays", "恢復雙螢幕中")
    } else if session.bypass {
      status = tr("Skipping this session", "本次連線已暫停切換")
    } else if let p = disabled {
      status =
        active != true
        ? tr("Waiting to restore", "等候恢復雙螢幕")
        : CGDisplayIsActive(p.other) == 0
          ? tr("Remote · Main only", "遠端連線中 · 僅使用主螢幕") : tr("Check secondary display", "請檢查副螢幕")
    } else if active == nil {
      status = tr("Session status unavailable", "未能讀取連線狀態")
    } else if pair()?.selected != true {
      status = tr("Automatic switching inactive", "此螢幕組合未啟用自動切換")
    } else if attempts.count > 0 && attempts.count < 3 && active == true {
      status = tr("Switch failed · Retrying", "切換失敗 · 正在重試")
    } else if attempts.count >= 3 && active == true {
      status = tr("Check display configuration", "請檢查螢幕設定")
    } else {
      status = tr("Ready · Waiting for Chrome Remote Desktop", "已啟用 · 等候 Chrome 遠端連線")
    }
    updateWindow(active)
    if item.button?.toolTip != status {
      item.button?.toolTip = status
      prefs.set(status, forKey: "monitorState")
    }
  }
}
let app = NSApplication.shared
#if MENU_TEST
  app.setActivationPolicy(.accessory)
#else
  if let id = Bundle.main.bundleIdentifier,
    NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: {
      $0.processIdentifier != getpid() && !$0.isTerminated
    }) != nil
  {
    if !args.contains("--background") {
      DistributedNotificationCenter.default().postNotificationName(
        Notification.Name(suite + ".show"), object: nil, userInfo: nil, deliverImmediately: true)
    }
    exit(0)
  }
  app.setActivationPolicy(.regular)
#endif
let monitor = Monitor()
#if MENU_TEST
  defer { prefs.removePersistentDomain(forName: suite) }
  let menu = NSMenu()
  monitor.shown = Pair(main: 1, other: 2, keep: "A", hide: "B")
  monitor.menuNeedsUpdate(menu)
  for (index, title, expected) in [
    (1, "Language", "Open Displays settings…"), (2, "語言 · Language", "開啟顯示器設定…"),
  ] {
    let sub = menu.items.compactMap { $0.submenu }.first {
      $0.items.contains { $0.title == "English" }
    }!
    monitor.selectLanguage(sub.items[index])
    monitor.menuNeedsUpdate(menu)
    precondition(menu.item(withTitle: title)?.submenu?.items[index].state == .on)
    precondition(menu.items.last?.title == expected)
    precondition(
      UserDefaults(suiteName: suite)?.string(forKey: "language")
        == Language.allCases[index].rawValue)
  }
  prefs.set("english", forKey: "language")
  monitor.shown?.save()
  monitor.menuNeedsUpdate(menu)
  precondition(menu.item(withTitle: "Disable automatic switching") != nil)
  monitor.shown = Pair(main: 1, other: 3, keep: "A", hide: "C")
  monitor.menuNeedsUpdate(menu)
  precondition(
    menu.item(withTitle: "Forget saved pair") != nil
      && menu.item(withTitle: "Disable automatic switching") == nil)
  if symbol != nil {
    precondition(menu.item(withTitle: "Replace saved pair with these displays") != nil)
  }
  monitor.persistSkip()
  monitor.session.inSession = true
  monitor.menuNeedsUpdate(menu)
  precondition(!monitor.canRestore && menu.item(withTitle: monitor.restoreTitle)?.action == nil)
  monitor.recovery = Recovery(original: monitor.shown!, needsHelp: true)
  monitor.menuNeedsUpdate(menu)
  precondition(monitor.canRestore && menu.item(withTitle: "Retry restore")?.action != nil)
  let restarted = Monitor()
  precondition(restarted.session.bypass)
  print("Menu and restart tests passed")
#else
  app.delegate = monitor
  DistributedNotificationCenter.default().addObserver(
    forName: Notification.Name(suite + ".show"), object: nil, queue: .main
  ) { _ in monitor.openWindow() }
  app.run()
#endif
