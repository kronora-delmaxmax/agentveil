import AppKit
import Carbon.HIToolbox
import Foundation

// AgentVeil 0.1 — free, local-only macOS menu-bar app that hides sensitive apps
// while an AI screen agent is running, plus a panic privacy curtain.
// No network. No telemetry. No screen recording permission needed.

let logPath = ProcessInfo.processInfo.environment["AGENTVEIL_LOG"] ?? "/tmp/agentveil.log"

func logLine(_ s: String) {
    let ts = ISO8601DateFormatter().string(from: Date())
    let line = "[\(ts)] \(s)\n"
    if let data = line.data(using: .utf8) {
        if FileManager.default.fileExists(atPath: logPath) {
            if let h = FileHandle(forWritingAtPath: logPath) {
                h.seekToEndOfFile(); h.write(data); h.closeFile()
            }
        } else {
            FileManager.default.createFile(atPath: logPath, contents: data)
        }
    }
    FileHandle.standardError.write(line.data(using: .utf8)!)
}

struct Config: Codable {
    var autoHide: Bool = true
    var sensitiveKeywords: [String] = [
        "1Password", "Bitwarden", "Keychain Access", "Passwords", "Wallet",
        "Alipay", "支付宝", "Bank", "银行", "Messages", "信息", "Mail", "邮件",
        "Photos", "照片", "Notes", "备忘录"
    ]
    var agentKeywords: [String] = [
        "Freefall", "Skydive", "ChatGPT", "OpenSky", "SeedDive",
        "computer use", "computer-use", "Claude"
    ]
    var ignoreApps: [String] = ["AgentVeil", "Finder", "Dock", "SystemUIServer"]

    static func load(from url: URL) -> Config {
        if let data = try? Data(contentsOf: url),
           let c = try? JSONDecoder().decode(Config.self, from: data) {
            return c
        }
        let d = Config()
        if let enc = try? JSONEncoder().encode(d) {
            try? enc.write(to: url, options: .atomic)
        }
        return d
    }
}

final class ShieldWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class CurtainWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var timer: Timer?
    var configURL: URL!
    var config: Config!
    var overlays: [CGWindowID: NSWindow] = [:] // target window id -> shield window
    var engagedByAgent = false
    var manualProtect = false
    var curtainWindows: [NSWindow] = []
    var hotKeyRef: EventHotKeyRef?
    var simulateAgent = false
    var lastAgentState = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let home = FileManager.default.homeDirectoryForCurrentUser
        let dir = home.appendingPathComponent(".agentveil")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        configURL = dir.appendingPathComponent("config.json")
        config = Config.load(from: configURL)
        let args = CommandLine.arguments
        simulateAgent = args.contains("--simulate-agent")
        logLine("AgentVeil 0.1 started (simulateAgent=\(simulateAgent)) config=\(configURL.path)")

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let btn = statusItem.button {
            btn.title = "🛡"
            btn.toolTip = "AgentVeil — hides sensitive apps while AI agents run"
        }
        rebuildMenu()
        registerHotKey()

        if args.contains("--curtain") { toggleCurtain(forceOn: true) }

        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer!, forMode: .common)
        tick()
    }

    // MARK: - Detection

    func tick() {
        let running = NSWorkspace.shared.runningApplications
        let agentNow = simulateAgent || running.contains { matches($0, keywords: config.agentKeywords) }
        if config.autoHide {
            if agentNow && !engagedByAgent {
                engagedByAgent = true
                logLine("AGENT_DETECTED → auto-protect engaged")
            } else if !agentNow && engagedByAgent {
                engagedByAgent = false
                logLine("AGENT_GONE → auto-protect released")
            }
        }
        let active = manualProtect || engagedByAgent
        if active {
            syncShields()
        } else if !overlays.isEmpty {
            clearShields()
        }
        lastAgentState = agentNow
        updateStatusIcon(active: active, agent: agentNow)
    }

    func matches(_ app: NSRunningApplication, keywords: [String]) -> Bool {
        if app.processIdentifier == ProcessInfo.processInfo.processIdentifier { return false }
        let name = (app.localizedName ?? "").lowercased()
        let bid = (app.bundleIdentifier ?? "").lowercased()
        let exe = (app.executableURL?.lastPathComponent ?? "").lowercased()
        for kw in keywords {
            let k = kw.lowercased()
            if k.isEmpty { continue }
            if name.contains(k) || bid.contains(k) || exe.contains(k) { return true }
        }
        return false
    }

    func isIgnored(_ app: NSRunningApplication) -> Bool {
        if matches(app, keywords: config.ignoreApps) { return true }
        // Never hide system UI / our own process
        let bid = app.bundleIdentifier ?? ""
        if bid.hasPrefix("com.apple.dock") || bid == "com.apple.finder" || bid == "com.apple.systemuiserver" { return true }
        return false
    }

    // MARK: - Shield overlays (pixel mask, no permissions needed)

    func primaryHeight() -> CGFloat {
        return NSScreen.screens.first?.frame.height ?? 1080
    }

    func syncShields() {
        // Which running apps are sensitive?
        var sensitivePids = Set<pid_t>()
        for app in NSWorkspace.shared.runningApplications {
            if isIgnored(app) { continue }
            if matches(app, keywords: config.sensitiveKeywords) {
                sensitivePids.insert(app.processIdentifier)
            }
        }
        var visibleTargets: [CGWindowID: (pid: pid_t, appKitRect: CGRect)] = [:]
        if !sensitivePids.isEmpty,
           let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
            let ph = primaryHeight()
            for w in list {
                guard let pidInt = w[kCGWindowOwnerPID as String] as? Int,
                      let pid = pid_t(exactly: pidInt), sensitivePids.contains(pid) else { continue }
                let layer = (w[kCGWindowLayer as String] as? Int) ?? 0
                if layer != 0 { continue }
                guard let wn = w[kCGWindowNumber as String] as? Int, let wid = CGWindowID(exactly: wn) else { continue }
                guard let bd = w[kCGWindowBounds as String] as? [String: Any],
                      let x = bd["X"] as? CGFloat, let y = bd["Y"] as? CGFloat,
                      let bw = bd["Width"] as? CGFloat, let bh = bd["Height"] as? CGFloat,
                      bw >= 30, bh >= 30 else { continue }
                // CG global origin is top-left of primary display; AppKit origin is bottom-left.
                let rect = CGRect(x: x, y: ph - y - bh, width: bw, height: bh)
                visibleTargets[wid] = (pid, rect)
            }
        }
        // Remove stale overlays
        for (wid, win) in overlays where visibleTargets[wid] == nil {
            win.orderOut(nil)
            overlays.removeValue(forKey: wid)
            logLine("SHIELD_REMOVE win=\(wid)")
        }
        // Create / update overlays
        for (wid, t) in visibleTargets {
            if let win = overlays[wid] {
                if win.frame != t.appKitRect { win.setFrame(t.appKitRect, display: true) }
            } else {
                let win = ShieldWindow(contentRect: t.appKitRect, styleMask: [.borderless], backing: .buffered, defer: false)
                win.isOpaque = true
                win.backgroundColor = NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.14, alpha: 1.0)
                win.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.floatingWindow)) + 2)
                win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
                win.ignoresMouseEvents = true
                win.animationBehavior = .none
                let label = NSTextField(labelWithString: "🛡 AgentVeil — shielded")
                label.alignment = .center
                label.font = NSFont.systemFont(ofSize: 15, weight: .semibold)
                label.textColor = NSColor(calibratedWhite: 0.72, alpha: 1)
                label.translatesAutoresizingMaskIntoConstraints = false
                let content = NSView(frame: CGRect(origin: .zero, size: t.appKitRect.size))
                content.addSubview(label)
                NSLayoutConstraint.activate([
                    label.centerXAnchor.constraint(equalTo: content.centerXAnchor),
                    label.centerYAnchor.constraint(equalTo: content.centerYAnchor)
                ])
                win.contentView = content
                win.orderFrontRegardless()
                overlays[wid] = win
                logLine("SHIELD_CREATE win=\(wid) pid=\(t.pid) rect=\(Int(t.appKitRect.minX)),\(Int(t.appKitRect.minY)),\(Int(t.appKitRect.width))x\(Int(t.appKitRect.height)))")
            }
        }
    }

    func clearShields() {
        for (wid, win) in overlays {
            win.orderOut(nil)
            logLine("SHIELD_REMOVE win=\(wid)")
        }
        overlays.removeAll()
    }

    // MARK: - Curtain

    func toggleCurtain(forceOn: Bool? = nil) {
        if !curtainWindows.isEmpty {
            if forceOn == true { return }
            for w in curtainWindows { w.orderOut(nil) }
            curtainWindows.removeAll()
            logLine("CURTAIN_OFF")
        } else {
            if forceOn == false { return }
            for screen in NSScreen.screens {
                let w = CurtainWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
                w.isOpaque = true
                w.backgroundColor = NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.14, alpha: 1.0)
                w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) + 1)
                w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
                w.ignoresMouseEvents = false
                let label = NSTextField(labelWithString: "🛡 AgentVeil — screen shielded\nPress ⌘⇧P to release")
                label.alignment = .center
                label.font = NSFont.systemFont(ofSize: 26, weight: .semibold)
                label.textColor = NSColor(calibratedWhite: 0.85, alpha: 1)
                label.translatesAutoresizingMaskIntoConstraints = false
                let content = NSView(frame: screen.frame)
                content.addSubview(label)
                NSLayoutConstraint.activate([
                    label.centerXAnchor.constraint(equalTo: content.centerXAnchor),
                    label.centerYAnchor.constraint(equalTo: content.centerYAnchor)
                ])
                w.contentView = content
                w.orderFrontRegardless()
                curtainWindows.append(w)
            }
            logLine("CURTAIN_ON screens=\(curtainWindows.count)")
        }
        rebuildMenu()
        updateStatusIcon(active: isProtected(), agent: lastAgentState)
    }

    // MARK: - Hotkey (⌘⇧P)

    func registerHotKey() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ -> OSStatus in
            DispatchQueue.main.async { (NSApp.delegate as? AppDelegate)?.toggleCurtain() }
            return noErr
        }, 1, &eventType, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x41564C31), id: 1) // 'AVL1'
        RegisterEventHotKey(UInt32(kVK_ANSI_P), UInt32(cmdKey | shiftKey), id, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    // MARK: - UI

    func isProtected() -> Bool {
        manualProtect || engagedByAgent || !curtainWindows.isEmpty
    }

    func updateStatusIcon(active: Bool, agent: Bool) {
        if let btn = statusItem.button {
            btn.title = active ? "🛡●" : "🛡"
            btn.toolTip = active
                ? "AgentVeil: PROTECTED (\(overlays.count) window(s) shielded\(agent ? ", agent detected" : ""))"
                : "AgentVeil: idle (no AI agent detected)"
        }
    }

    func rebuildMenu() {
        let m = NSMenu()
        let st = NSMenuItem(title: statusLine(), action: nil, keyEquivalent: "")
        st.isEnabled = false
        m.addItem(st)
        m.addItem(.separator())

        let curtain = NSMenuItem(title: curtainWindows.isEmpty ? "Privacy curtain (⌘⇧P)" : "Release privacy curtain (⌘⇧P)", action: #selector(menuCurtain), keyEquivalent: "")
        curtain.target = self
        m.addItem(curtain)

        let protect = NSMenuItem(title: manualProtect ? "Stop manual protection" : "Protect now (manual)", action: #selector(menuManual), keyEquivalent: "")
        protect.target = self
        m.addItem(protect)

        let auto = NSMenuItem(title: "Auto-protect while AI agent runs", action: #selector(menuToggleAuto), keyEquivalent: "")
        auto.target = self
        auto.state = config.autoHide ? .on : .off
        m.addItem(auto)

        m.addItem(.separator())
        let openCfg = NSMenuItem(title: "Open config folder…", action: #selector(menuOpenConfig), keyEquivalent: "")
        openCfg.target = self
        m.addItem(openCfg)
        let reveal = NSMenuItem(title: "Remove shields now", action: #selector(menuReveal), keyEquivalent: "")
        reveal.target = self
        m.addItem(reveal)
        m.addItem(.separator())
        let quit = NSMenuItem(title: "Quit AgentVeil", action: #selector(menuQuit), keyEquivalent: "q")
        quit.target = self
        m.addItem(quit)
        statusItem.menu = m
    }

    func statusLine() -> String {
        if !curtainWindows.isEmpty { return "🛡 Curtain ON" }
        if isProtected() {
            let why = engagedByAgent ? "agent running" : "manual"
            return "🛡 Protected (\(why)) · \(overlays.count) shielded"
        }
        return "Idle · watching for AI agents"
    }

    @objc func menuCurtain() { toggleCurtain() }
    @objc func menuManual() {
        manualProtect.toggle()
        logLine("MANUAL_PROTECT \(manualProtect)")
        if !manualProtect && !engagedByAgent { clearShields() }
        rebuildMenu()
        updateStatusIcon(active: isProtected(), agent: lastAgentState)
    }
    @objc func menuToggleAuto() {
        config.autoHide.toggle()
        if let enc = try? JSONEncoder().encode(config) {
            try? enc.write(to: configURL, options: .atomic)
        }
        if !config.autoHide && engagedByAgent {
            engagedByAgent = false
        }
        rebuildMenu()
    }
    @objc func menuOpenConfig() {
        NSWorkspace.shared.activateFileViewerSelecting([configURL])
        NSWorkspace.shared.open(configURL.deletingLastPathComponent())
    }
    @objc func menuReveal() {
        clearShields()
        rebuildMenu()
        updateStatusIcon(active: isProtected(), agent: lastAgentState)
    }
    @objc func menuQuit() {
        clearShields()
        NSApp.terminate(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        clearShields()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
