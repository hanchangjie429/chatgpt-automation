import AppKit
import Foundation

private func require(_ condition: @autoclosure () -> Bool, _ detail: String) {
    if !condition() { fputs("FAIL: \(detail)\n", stderr); exit(1) }
}

if CommandLine.arguments.contains("--self-test") {
    var c = BreakClock()
    require(c.remaining == 1200 && c.stage == .work, "default interval")
    c.tick(4, awake: false)
    c.tick(500, awake: true)
    require(c.remaining == 1200, "sleep and timer stalls do not count")
    c.tick(4, awake: true)
    c.togglePause(); c.tick(4, awake: true)
    require(c.paused && c.remaining == 1196, "pause preserves work")
    c.togglePause(); c.changeInterval(1)
    for _ in 0..<60 { c.tick(1, awake: true) }
    require(c.remaining == 20 && c.stage == .rest, "automatically enters rest")
    c.postpone()
    require(c.remaining == 300 && c.stage == .snooze, "snooze length")
    for _ in 0..<60 { c.tick(5, awake: true) }
    require(c.stage == .rest && c.remaining == 20, "automatically rests after snooze")
    c.takeBreak()
    require(c.remaining == 20 && c.stage == .rest, "rest duration")
    c.changeInterval(30)
    require(c.remaining == 20 && c.stage == .rest, "settings preserve a break")
    for _ in 0..<20 { c.tick(1, awake: true) }
    require(c.remaining == 1800 && c.stage == .work, "next cycle uses new interval")
    c.changeRestSeconds(75)
    c.takeBreak()
    require(c.remaining == 75 && c.stage == .rest, "custom countdown starts at selected length")
    c.changeRestSeconds(10)
    require(c.remaining == 75, "current break does not unexpectedly change")
    c.reset(); c.takeBreak()
    require(c.remaining == 10, "next break uses new setting")
    c.changeRestSeconds(601)
    require(c.restSeconds == 10, "rejects invalid input")
    require(BreakClock(restSeconds: 0).restSeconds == 20, "invalid saved setting falls back to default")
    print("PASS: timer, rest settings, bounds, pause, sleep and snooze")
    exit(0)
}

final class RestWindow: NSWindow {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onEscape?() } else { super.keyDown(with: event) }
    }
}

final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let defaults = UserDefaults.standard
    private let smoke = CommandLine.arguments.contains("--ui-smoke-test")
    private var clock = BreakClock()
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private let stateItem = NSMenuItem(title: "正在计时", action: nil, keyEquivalent: "")
    private let pauseItem = NSMenuItem(title: "暂停", action: #selector(togglePause), keyEquivalent: "")
    private let restItem = NSMenuItem(title: "现在休息", action: #selector(startRest), keyEquivalent: "")
    private var intervalItems = [NSMenuItem]()
    private var durationItems = [NSMenuItem]()
    private let durationMenuItem = NSMenuItem(title: "休息时长", action: nil, keyEquivalent: "")
    private var editingDuration = false
    private var window: RestWindow?
    private var previousApp: NSRunningApplication?
    private var timerLabel: NSTextField!
    private var timer: Timer?
    private var lastTick = ProcessInfo.processInfo.systemUptime
    private var asleep = false, screenAsleep = false, sessionActive = true
    private var awake: Bool { !asleep && !screenAsleep && sessionActive }

    private func item(_ title: String, _ selector: Selector) -> NSMenuItem {
        let v = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        v.target = self; return v
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        clock = BreakClock(minutes: smoke ? 1 : (defaults.object(forKey: "interval") as? Int ?? 20),
                           restSeconds: smoke ? 20 : (defaults.object(forKey: "restSeconds") as? Int ?? 20))
        if !smoke && defaults.bool(forKey: "paused") { clock.togglePause() }
        buildMenu()
        render()
        if smoke {
            runSmokeTest()
            NSApp.terminate(nil)
            return
        }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(systemSleep(_:)), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(systemWake(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(screenSleep(_:)), name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(screenWake(_:)), name: NSWorkspace.screensDidWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(sessionSleep(_:)), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(sessionWake(_:)), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        let t = Timer(timeInterval: 0.35, target: self, selector: #selector(pulse), userInfo: nil, repeats: true)
        t.tolerance = 0.06
        RunLoop.main.add(t, forMode: .common)
        timer = t
        resetTick()
    }
    private func runSmokeTest() {
        require(statusItem.menu === menu && window == nil, "normal work does not cover screen")
        for _ in 0..<12 { clock.tick(5, awake: true) }
        render()
        require(clock.stage == .rest && window?.isVisible == true, "timer opened the fullscreen window without input")
        require(NSScreen.screens.contains(where: { $0.frame == window?.frame }), "window covers exactly one display")
        require(timerLabel.stringValue == "00:20", "countdown text")
        for _ in 0..<20 { clock.tick(1, awake: true) }
        render()
        require(clock.stage == .work && window == nil, "automatic exit after 20 seconds")
        startRest()
        window?.cancelOperation(nil)
        require(clock.stage == .work && window == nil, "Escape action exits")
        startRest(); snooze()
        require(clock.stage == .snooze && clock.remaining == 300 && window == nil, "snooze dismisses")
        let preset = durationItems.first { $0.tag == 45 }!
        selectRestLength(preset)
        startRest()
        require(clock.remaining == 45 && timerLabel.stringValue == "00:45", "menu selection drives fullscreen clock")
        require(!durationMenuItem.isEnabled, "duration settings disabled during fullscreen")
        finishRest()
        saveRestLength(90)
        require(durationMenuItem.title == "休息时长：1 分 30 秒", "custom duration shown in menu")
        for _ in 0..<12 { clock.tick(5, awake: true) }
        render()
        require(timerLabel.stringValue == "01:30" && window?.isVisible == true, "automatic fullscreen respects configured duration")
        finishRest()
        print("PASS: AppKit fullscreen, automatic exit, Escape, snooze and selectable duration")
        fflush(stdout)
    }
    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.menu = menu; menu.delegate = self; menu.autoenablesItems = false
        [pauseItem, restItem].forEach { $0.target = self }
        stateItem.isEnabled = false
        menu.addItem(stateItem); menu.addItem(.separator())
        menu.addItem(restItem); menu.addItem(pauseItem)
        let sub = NSMenu(); sub.autoenablesItems = false
        for value in [15, 20, 30, 45, 60, 1] {
            let option = item(value == 1 ? "1 分钟（试用）" : "\(value) 分钟", #selector(selectInterval(_:)))
            option.tag = value; sub.addItem(option); intervalItems.append(option)
        }
        let interval = NSMenuItem(title: "提醒间隔", action: nil, keyEquivalent: "")
        interval.submenu = sub; menu.addItem(interval)
        let durations = NSMenu()
        durations.autoenablesItems = false
        for seconds in [20, 30, 45, 60, 120] {
            let option = item(restLengthText(seconds), #selector(selectRestLength(_:)))
            option.tag = seconds; durations.addItem(option); durationItems.append(option)
        }
        durations.addItem(.separator())
        durations.addItem(item("自定义…", #selector(customRestLength)))
        durationMenuItem.submenu = durations; menu.addItem(durationMenuItem)
        menu.addItem(.separator()); menu.addItem(item("退出远眺", #selector(quit)))
    }
    func menuWillOpen(_ menu: NSMenu) { render() }
    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if let w = window, let display = w.screen ?? currentScreen() { w.setFrame(display.frame, display: true) }
    }
    private func textTime(_ seconds: Double) -> String {
        let t = Int(ceil(seconds))
        return String(format: "%02d:%02d", t / 60, t % 60)
    }
    private func currentScreen() -> NSScreen? {
        let point = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main
    }
    private func showRest() {
        guard window == nil, let display = currentScreen() else { return }
        let p = RestWindow(contentRect: display.frame, styleMask: [.borderless], backing: .buffered, defer: false, screen: display)
        p.setFrame(display.frame, display: false)
        p.title = "远眺休息"
        p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isReleasedWhenClosed = false
        p.backgroundColor = NSColor(srgbRed: 0.047, green: 0.085, blue: 0.075, alpha: 1)
        p.appearance = NSAppearance(named: .darkAqua)
        p.onEscape = { [weak self] in self?.finishRest() }

        let body = NSView()
        let title = NSTextField(labelWithString: "远眺一下")
        title.font = .systemFont(ofSize: 36, weight: .semibold)
        let hint = NSTextField(labelWithString: "看向约 6 米外，放松眨眼。")
        hint.font = .systemFont(ofSize: 18)
        hint.textColor = NSColor(srgbRed: 0.68, green: 0.78, blue: 0.72, alpha: 1)
        timerLabel = NSTextField(labelWithString: textTime(clock.remaining))
        timerLabel.font = .monospacedDigitSystemFont(ofSize: 72, weight: .light)
        timerLabel.textColor = NSColor(srgbRed: 0.78, green: 0.89, blue: 0.82, alpha: 1)
        let exit = NSButton(title: "提前结束（Esc）", target: self, action: #selector(finishRest))
        let later = NSButton(title: "推迟 5 分钟", target: self, action: #selector(snooze))
        let buttons = NSStackView(views: [exit, later]); buttons.orientation = .horizontal; buttons.spacing = 12
        let center = NSStackView(views: [title, hint, timerLabel, buttons])
        center.orientation = .vertical; center.alignment = .centerX; center.spacing = 16
        center.translatesAutoresizingMaskIntoConstraints = false
        body.addSubview(center)
        NSLayoutConstraint.activate([center.centerXAnchor.constraint(equalTo: body.centerXAnchor), center.centerYAnchor.constraint(equalTo: body.centerYAnchor)])
        p.contentView = body
        window = p

        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        if smoke { p.orderFrontRegardless() }
        else {
            if #available(macOS 14.0, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
            p.makeKeyAndOrderFront(nil)
        }
    }
    private func hideRest(restore: Bool) {
        guard let w = window else { return }
        let wasActive = NSApp.isActive
        w.orderOut(nil); window = nil; timerLabel = nil
        if restore && !smoke && wasActive { _ = previousApp?.activate(options: []) }
        previousApp = nil
    }
    private func render() {
        let stage = clock.stage
        let text: String
        if clock.paused { text = "已暂停 · 剩余 \(textTime(clock.remaining))" }
        else {
            switch stage {
            case .work: text = "距离下次休息 \(textTime(clock.remaining))"
            case .rest: text = "休息中 · \(textTime(clock.remaining))"
            case .snooze: text = "稍后休息 · \(textTime(clock.remaining))"
            }
        }
        if stateItem.title != text { stateItem.title = text; statusItem.button?.toolTip = "远眺 · " + text }
        pauseItem.title = clock.paused ? "继续计时" : "暂停"
        restItem.isEnabled = stage != .rest
        for choice in intervalItems { choice.state = choice.tag == clock.interval ? .on : .off }
        let durationTitle = "休息时长：" + restLengthText(clock.restSeconds)
        if durationMenuItem.title != durationTitle { durationMenuItem.title = durationTitle }
        durationMenuItem.isEnabled = stage != .rest
        for choice in durationItems { choice.state = choice.tag == clock.restSeconds ? .on : .off }
        let symbol = clock.paused ? "pause.circle" : stage == .rest ? "eye.circle.fill" : "eye"
        if statusItem.button?.image?.accessibilityDescription != symbol {
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: symbol)
            image?.isTemplate = true; statusItem.button?.image = image
            statusItem.button?.setAccessibilityLabel("远眺 · 护眼休息")
        }
        if awake && !clock.paused && stage == .rest {
            showRest()
            let time = textTime(clock.remaining)
            if let label = timerLabel, label.stringValue != time { label.stringValue = time }
        } else { hideRest(restore: awake) }
    }
    private func resetTick() { lastTick = ProcessInfo.processInfo.systemUptime }
    @objc private func pulse() {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - lastTick; lastTick = now
        clock.tick(elapsed, awake: awake && !editingDuration); render()
    }
    @objc private func systemSleep(_ n: Notification) { asleep = true; resetTick(); render() }
    @objc private func systemWake(_ n: Notification) { asleep = false; resetTick(); render() }
    @objc private func screenSleep(_ n: Notification) { screenAsleep = true; resetTick(); render() }
    @objc private func screenWake(_ n: Notification) { screenAsleep = false; resetTick(); render() }
    @objc private func sessionSleep(_ n: Notification) { sessionActive = false; resetTick(); render() }
    @objc private func sessionWake(_ n: Notification) { sessionActive = true; resetTick(); render() }
    @objc private func startRest() {
        clock.takeBreak()
        if !smoke { defaults.set(clock.paused, forKey: "paused") }
        resetTick(); render()
    }
    @objc private func finishRest() {
        guard clock.stage == .rest else { return }
        clock.reset(); resetTick(); render()
    }
    @objc private func snooze() { clock.postpone(); resetTick(); render() }
    @objc private func togglePause() {
        clock.togglePause(); defaults.set(clock.paused, forKey: "paused")
        resetTick(); render()
    }
    @objc private func selectInterval(_ sender: NSMenuItem) {
        clock.changeInterval(sender.tag); defaults.set(clock.interval, forKey: "interval")
        resetTick(); render()
    }
    private func restLengthText(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) 秒" }
        let minutes = seconds / 60, remainder = seconds % 60
        return remainder == 0 ? "\(minutes) 分钟" : "\(minutes) 分 \(remainder) 秒"
    }
    private func saveRestLength(_ value: Int) {
        clock.changeRestSeconds(value)
        if !smoke { defaults.set(clock.restSeconds, forKey: "restSeconds") }
        render()
    }
    @objc private func selectRestLength(_ sender: NSMenuItem) { saveRestLength(sender.tag) }
    @objc private func customRestLength() {
        guard clock.stage != .rest && !editingDuration else { return }
        editingDuration = true
        defer { editingDuration = false; resetTick(); render() }
        if #available(macOS 14.0, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
        let alert = NSAlert()
        alert.messageText = "自定义休息时长"
        alert.informativeText = "请输入 5 到 600 秒之间的整数。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        let field = NSTextField(frame: NSRect(x:0,y:0,width:230,height:24))
        field.stringValue = String(clock.restSeconds)
        field.setAccessibilityLabel("休息秒数")
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        while alert.runModal() == .alertFirstButtonReturn {
            let value = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if let seconds = Int(value), BreakClock.allowedRestSeconds.contains(seconds) {
                saveRestLength(seconds)
                return
            }
            alert.informativeText = "这个数值无效。请输入 5 到 600 秒之间的整数。"
        }
    }
    @objc private func quit() { hideRest(restore: true); NSApp.terminate(nil) }
}

let app = NSApplication.shared
let delegate = Controller()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

