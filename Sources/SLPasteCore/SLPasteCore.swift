import Foundation
import Cocoa
import ApplicationServices

// MARK: - Models & Configuration

public struct AppInfo: Equatable, Sendable {
    public let pid: pid_t
    public let name: String
    public let bundleId: String

    public init(pid: pid_t, name: String, bundleId: String) {
        self.pid = pid
        self.name = name
        self.bundleId = bundleId
    }

    public func matches(patterns: [String]) -> Bool {
        let lowerBundle = bundleId.lowercased()
        let lowerName = name.lowercased()
        return patterns.contains { raw in
            let p = raw.lowercased()
            return !p.isEmpty && (lowerBundle.contains(p) || lowerName.contains(p))
        }
    }
}

public enum TargetMode: String, Equatable, Sendable {
    case auto
    case current
    case previous
}

public enum RestorePolicy: String, Equatable, Sendable {
    case auto
    case always
    case never
}

public enum CaptureMethod: String, Equatable, Sendable {
    case accessibility
    case clipboard
    case none
    case error
}

public struct SLPasteConfig: Equatable, Sendable {
    public static let defaultTransientLaunchers: [String] = [
        "com.raycast.macos",
        "com.runningwithcrayons.alfred",
        "com.apple.spotlight",
        "at.obdev.launchbar",
        "com.blacktree.quicksilver",
        "com.stairways.keyboardmaestro.engine",
        "com.hegenberg.bettertouchtool",
        "com.apple.shortcuts"
    ]

    public var targetMode: TargetMode = .auto
    public var restorePolicy: RestorePolicy = .auto
    public var isTTY: Bool = false
    public var useAX: Bool = true
    public var useClipboardFallback: Bool = true
    public var failOnEmpty: Bool = false
    public var excludedApps: [String] = SLPasteConfig.defaultTransientLaunchers

    public var initialDelay: TimeInterval = 0.0
    public var waitDismissTimeout: TimeInterval = 0.6
    public var focusSwitchTimeout: TimeInterval = 2.0
    public var postSwitchDelay: TimeInterval = 0.15
    public var captureTimeout: TimeInterval = 1.2
    public var pollInterval: TimeInterval = 0.05
    public var keyDelay: TimeInterval = 0.04
    public var debug: Bool = false

    public init() {}
}

public struct SLPasteResult: Equatable, Sendable {
    public let text: String?
    public let exitCode: Int32
    public let method: CaptureMethod

    public init(text: String?, exitCode: Int32, method: CaptureMethod) {
        self.text = text
        self.exitCode = exitCode
        self.method = method
    }
}

// MARK: - Protocols for Dependency Injection

public protocol WorkspaceProvider {
    func frontmostApp() -> AppInfo?
    func topNonExcludedWindowApp(excludingPids: Set<pid_t>, excludingPatterns: [String]) -> AppInfo?
    func activate(pid: pid_t) -> Bool
    func hide(pid: pid_t) -> Bool
    func unhideAndActivate(pid: pid_t)
}

public protocol AccessibilityProvider {
    func isTrusted() -> Bool
    func selectedText(for pid: pid_t) -> String?
}

public protocol PasteboardProvider {
    var changeCount: Int { get }
    func snapshot() -> [[String: Data]]
    func clear()
    func restore(_ snapshot: [[String: Data]])
    func readString() -> String?
}

public protocol InputSimulator {
    func sendCopyCommand()
}

public protocol Sleeper {
    func sleep(for duration: TimeInterval)
}

// MARK: - System Implementations

public final class RunLoopSleeper: Sleeper {
    public init() {}

    public func sleep(for duration: TimeInterval) {
        guard duration > 0 else { return }
        let deadline = Date().addingTimeInterval(duration)
        RunLoop.current.run(until: deadline)
    }
}

public final class SystemWorkspace: WorkspaceProvider {
    private static let systemIgnoredPrefixes = [
        "com.apple.dock",
        "com.apple.systemuiserver",
        "com.apple.controlcenter",
        "com.apple.notificationcenterui",
        "com.apple.windowmanager"
    ]

    public init() {}

    private func appInfo(from app: NSRunningApplication) -> AppInfo {
        AppInfo(
            pid: app.processIdentifier,
            name: app.localizedName ?? "Unknown",
            bundleId: app.bundleIdentifier ?? ""
        )
    }

    public func frontmostApp() -> AppInfo? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        return appInfo(from: app)
    }

    public func topNonExcludedWindowApp(excludingPids: Set<pid_t>, excludingPatterns: [String]) -> AppInfo? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windowList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }

        for window in windowList {
            guard let layer = window[kCGWindowLayer as String] as? Int, layer == 0 else {
                continue
            }
            guard let pidNum = window[kCGWindowOwnerPID as String] as? Int32 else {
                continue
            }
            if excludingPids.contains(pidNum) {
                continue
            }
            if let alpha = window[kCGWindowAlpha as String] as? Double, alpha <= 0.01 {
                continue
            }
            guard let app = NSRunningApplication(processIdentifier: pidNum),
                  app.activationPolicy == .regular else {
                continue
            }
            let info = appInfo(from: app)
            let bid = info.bundleId.lowercased()
            if Self.systemIgnoredPrefixes.contains(where: { bid.hasPrefix($0) }) {
                continue
            }
            if info.matches(patterns: excludingPatterns) {
                continue
            }
            return info
        }
        return nil
    }

    public func activate(pid: pid_t) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return false }
        return app.activate()
    }

    public func hide(pid: pid_t) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return false }
        return app.hide()
    }

    public func unhideAndActivate(pid: pid_t) {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        app.unhide()
        app.activate()
    }
}

public final class SystemAccessibility: AccessibilityProvider {
    public init() {}

    public func isTrusted() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false]
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    public func selectedText(for pid: pid_t) -> String? {
        let appElement = AXUIElementCreateApplication(pid)

        var focusedValue: CFTypeRef?
        let focusErr = AXUIElementCopyAttributeValue(
            appElement,
            kAXFocusedUIElementAttribute as CFString,
            &focusedValue
        )

        if focusErr == .success, let focused = focusedValue {
            let focusedElement = focused as! AXUIElement
            if let text = extractSelectedText(from: focusedElement) {
                return text
            }
        }

        let systemWide = AXUIElementCreateSystemWide()
        var sysFocused: CFTypeRef?
        if AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &sysFocused
        ) == .success, let focused = sysFocused {
            let focusedElement = focused as! AXUIElement
            var elemPid: pid_t = 0
            if AXUIElementGetPid(focusedElement, &elemPid) == .success, elemPid == pid {
                if let text = extractSelectedText(from: focusedElement) {
                    return text
                }
            }
        }

        return nil
    }

    private func extractSelectedText(from element: AXUIElement) -> String? {
        var selectedValue: CFTypeRef?
        if AXUIElementCopyAttributeValue(
            element,
            kAXSelectedTextAttribute as CFString,
            &selectedValue
        ) == .success, let text = selectedValue as? String, !text.isEmpty {
            return text
        }
        return nil
    }
}

public final class SystemPasteboard: PasteboardProvider {
    private let pasteboard = NSPasteboard.general

    public init() {}

    public var changeCount: Int {
        pasteboard.changeCount
    }

    public func snapshot() -> [[String: Data]] {
        guard let items = pasteboard.pasteboardItems else { return [] }
        return items.map { item in
            var dict: [String: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dict[type.rawValue] = data
                }
            }
            return dict
        }
    }

    public func clear() {
        pasteboard.clearContents()
    }

    public func restore(_ snapshot: [[String: Data]]) {
        pasteboard.clearContents()
        guard !snapshot.isEmpty else { return }
        let items: [NSPasteboardItem] = snapshot.map { dict in
            let item = NSPasteboardItem()
            for (rawType, data) in dict {
                item.setData(data, forType: NSPasteboard.PasteboardType(rawType))
            }
            return item
        }
        pasteboard.writeObjects(items)
    }

    public func readString() -> String? {
        pasteboard.string(forType: .string)
    }
}

public final class SystemInput: InputSimulator {
    private let sleeper: Sleeper
    private let keyDelay: TimeInterval

    public init(sleeper: Sleeper, keyDelay: TimeInterval = 0.04) {
        self.sleeper = sleeper
        self.keyDelay = keyDelay
    }

    public func sendCopyCommand() {
        let src = CGEventSource(stateID: .hidSystemState)

        let cmdDown = CGEvent(keyboardEventSource: src, virtualKey: 0x37, keyDown: true)
        cmdDown?.flags = .maskCommand
        let cDown = CGEvent(keyboardEventSource: src, virtualKey: 0x08, keyDown: true)
        cDown?.flags = .maskCommand
        let cUp = CGEvent(keyboardEventSource: src, virtualKey: 0x08, keyDown: false)
        cUp?.flags = .maskCommand
        let cmdUp = CGEvent(keyboardEventSource: src, virtualKey: 0x37, keyDown: false)

        cmdDown?.post(tap: .cghidEventTap); sleeper.sleep(for: keyDelay)
        cDown?.post(tap: .cghidEventTap);   sleeper.sleep(for: keyDelay)
        cUp?.post(tap: .cghidEventTap);     sleeper.sleep(for: keyDelay)
        cmdUp?.post(tap: .cghidEventTap);   sleeper.sleep(for: keyDelay)
    }
}

// MARK: - Core Engine

public final class SLPasteApp {
    private let workspace: WorkspaceProvider
    private let accessibility: AccessibilityProvider
    private let pasteboard: PasteboardProvider
    private let input: InputSimulator
    private let sleeper: Sleeper
    private let logger: (String) -> Void
    private let errorLogger: (String) -> Void

    public init(
        workspace: WorkspaceProvider,
        accessibility: AccessibilityProvider,
        pasteboard: PasteboardProvider,
        input: InputSimulator,
        sleeper: Sleeper,
        logger: @escaping (String) -> Void = { fputs("[DEBUG] \($0)\n", stderr) },
        errorLogger: @escaping (String) -> Void = { fputs("[ERROR] \($0)\n", stderr) }
    ) {
        self.workspace = workspace
        self.accessibility = accessibility
        self.pasteboard = pasteboard
        self.input = input
        self.sleeper = sleeper
        self.logger = logger
        self.errorLogger = errorLogger
    }

    public func run(config: SLPasteConfig) -> SLPasteResult {
        func log(_ msg: String) {
            if config.debug { logger(msg) }
        }

        if config.initialDelay > 0 {
            log("Waiting initial delay: \(config.initialDelay)s...")
            sleeper.sleep(for: config.initialDelay)
        }

        if !accessibility.isTrusted() {
            errorLogger("Accessibility permissions missing. Grant access to the parent app (e.g. Raycast, Alfred, or your Terminal) in System Settings -> Privacy & Security -> Accessibility.")
            return SLPasteResult(text: nil, exitCode: 1, method: .error)
        }

        guard let initialApp = workspace.frontmostApp() else {
            errorLogger("Could not identify frontmost application.")
            return SLPasteResult(text: nil, exitCode: 1, method: .error)
        }

        let isTransientInvoker = initialApp.matches(patterns: config.excludedApps)
        log("Start (mode=\(config.targetMode.rawValue), tty=\(config.isTTY), transient=\(isTransientInvoker), frontmost=\(initialApp.name) [\(initialApp.bundleId)] pid=\(initialApp.pid))")

        var targetApp = initialApp
        var didSwitchFocus = false
        var switchedAwayFromPersistentRunner = false

        switch config.targetMode {
        case .current:
            log("Target mode=current; keeping '\(targetApp.name)'.")

        case .previous:
            if let switched = switchAway(from: initialApp, config: config, log: log) {
                targetApp = switched
                didSwitchFocus = true
                switchedAwayFromPersistentRunner = !isTransientInvoker
            } else {
                errorLogger("Failed to switch focus away from '\(initialApp.name)'.")
                return SLPasteResult(text: nil, exitCode: 1, method: .error)
            }

        case .auto:
            if isTransientInvoker {
                if config.waitDismissTimeout > 0 {
                    log("Transient invoker '\(initialApp.name)' is frontmost; waiting up to \(config.waitDismissTimeout)s for auto-dismiss...")
                    if let settled = waitForAppChange(
                        from: initialApp.pid,
                        excludingPatterns: config.excludedApps,
                        timeout: config.waitDismissTimeout,
                        pollInterval: config.pollInterval
                    ) {
                        log("Transient invoker yielded focus naturally to '\(settled.name)' (pid=\(settled.pid)).")
                        targetApp = settled
                        didSwitchFocus = true
                    }
                }
                if !didSwitchFocus {
                    log("Transient invoker still frontmost; explicitly switching to previous window...")
                    if let switched = switchAway(from: initialApp, config: config, log: log) {
                        targetApp = switched
                        didSwitchFocus = true
                    } else {
                        errorLogger("Failed to switch focus away from '\(initialApp.name)'.")
                        return SLPasteResult(text: nil, exitCode: 1, method: .error)
                    }
                }
                switchedAwayFromPersistentRunner = false
            } else if config.isTTY {
                log("Interactive TTY detected; switching away from '\(initialApp.name)'...")
                if let switched = switchAway(from: initialApp, config: config, log: log) {
                    targetApp = switched
                    didSwitchFocus = true
                    switchedAwayFromPersistentRunner = true
                } else {
                    errorLogger("Failed to switch focus away from terminal '\(initialApp.name)'.")
                    return SLPasteResult(text: nil, exitCode: 1, method: .error)
                }
            } else {
                log("Non-TTY & non-transient; assuming '\(initialApp.name)' is already the target.")
            }
        }

        let shouldRestoreRunner: Bool
        switch config.restorePolicy {
        case .always: shouldRestoreRunner = didSwitchFocus
        case .never:  shouldRestoreRunner = false
        case .auto:   shouldRestoreRunner = switchedAwayFromPersistentRunner
        }

        defer {
            if shouldRestoreRunner {
                log("Restoring focus to runner '\(initialApp.name)' (pid=\(initialApp.pid)).")
                workspace.unhideAndActivate(pid: initialApp.pid)
            }
        }

        if didSwitchFocus && config.postSwitchDelay > 0 {
            sleeper.sleep(for: config.postSwitchDelay)
        }

        // Fast Path: Accessibility API
        if config.useAX {
            log("Attempting AXSelectedText on '\(targetApp.name)' (pid=\(targetApp.pid))...")
            if let axText = accessibility.selectedText(for: targetApp.pid), !axText.isEmpty {
                log("SUCCESS via Accessibility API (\(axText.count) chars).")
                return SLPasteResult(text: axText, exitCode: 0, method: .accessibility)
            }
            log("AXSelectedText returned empty/nil.")
        }

        // Fallback Path: ClipboardGuard + Cmd+C
        if config.useClipboardFallback {
            log("Falling back to Cmd+C capture on '\(targetApp.name)' (pid=\(targetApp.pid))...")
            let savedClipboard = pasteboard.snapshot()
            defer {
                pasteboard.restore(savedClipboard)
                log("Original clipboard restored.")
            }

            pasteboard.clear()
            let baselineCount = pasteboard.changeCount
            input.sendCopyCommand()

            let maxPolls = max(1, Int(ceil(config.captureTimeout / max(config.pollInterval, 0.001))))
            for _ in 0..<maxPolls {
                if pasteboard.changeCount != baselineCount {
                    if let text = pasteboard.readString(), !text.isEmpty {
                        log("SUCCESS via Cmd+C (\(text.count) chars).")
                        return SLPasteResult(text: text, exitCode: 0, method: .clipboard)
                    } else {
                        log("Clipboard changed but contained no string.")
                        return SLPasteResult(text: nil, exitCode: config.failOnEmpty ? 2 : 0, method: .none)
                    }
                }
                sleeper.sleep(for: config.pollInterval)
            }
            log("No selection captured (clipboard unchanged after \(config.captureTimeout)s).")
        }

        return SLPasteResult(text: nil, exitCode: config.failOnEmpty ? 2 : 0, method: .none)
    }

    private func waitForAppChange(
        from excludedPid: pid_t,
        excludingPatterns: [String],
        timeout: TimeInterval,
        pollInterval: TimeInterval
    ) -> AppInfo? {
        let maxPolls = max(1, Int(ceil(timeout / max(pollInterval, 0.001))))
        for _ in 0..<maxPolls {
            if let current = workspace.frontmostApp(),
               current.pid != excludedPid,
               !current.matches(patterns: excludingPatterns) {
                return current
            }
            sleeper.sleep(for: pollInterval)
        }
        return nil
    }

    private func switchAway(from runner: AppInfo, config: SLPasteConfig, log: (String) -> Void) -> AppInfo? {
        if let candidate = workspace.topNonExcludedWindowApp(
            excludingPids: [runner.pid],
            excludingPatterns: config.excludedApps
        ) {
            log("Strategy A: Activating '\(candidate.name)' (pid=\(candidate.pid)) from window stack...")
            _ = workspace.activate(pid: candidate.pid)
            if let active = waitForAppChange(
                from: runner.pid,
                excludingPatterns: config.excludedApps,
                timeout: config.focusSwitchTimeout,
                pollInterval: config.pollInterval
            ) {
                log("Strategy A succeeded: frontmost is '\(active.name)' (pid=\(active.pid)).")
                return active
            }
            log("Strategy A timed out waiting for '\(candidate.name)' to activate.")
        } else {
            log("Strategy A: No candidate window found via window stack.")
        }

        log("Strategy B: Hiding '\(runner.name)' (pid=\(runner.pid))...")
        _ = workspace.hide(pid: runner.pid)
        return waitForAppChange(
            from: runner.pid,
            excludingPatterns: config.excludedApps,
            timeout: config.focusSwitchTimeout,
            pollInterval: config.pollInterval
        )
    }
}

// MARK: - CLI Argument Parsing

public struct ParsedCLI: Equatable {
    public let config: SLPasteConfig
    public let showHelp: Bool
    public let showVersion: Bool
}

public func parseCLIArgs(_ args: [String], isTTY: Bool) -> ParsedCLI {
    var config = SLPasteConfig()
    config.isTTY = isTTY
    var showHelp = false
    var showVersion = false
    var customExcludes: [String] = []
    var disableDefaultExcludes = false

    for arg in args.dropFirst() {
        switch arg {
        case "-h", "--help":
            showHelp = true
        case "-v", "--version":
            showVersion = true
        case "-d", "--debug":
            config.debug = true
        case "--target=current":
            config.targetMode = .current
        case "--target=previous":
            config.targetMode = .previous
        case "--target=auto":
            config.targetMode = .auto
        case "--restore=auto":
            config.restorePolicy = .auto
        case "--restore=always":
            config.restorePolicy = .always
        case "--restore=never":
            config.restorePolicy = .never
        case "--ax-only":
            config.useAX = true
            config.useClipboardFallback = false
        case "--no-ax":
            config.useAX = false
            config.useClipboardFallback = true
        case "--fail-on-empty":
            config.failOnEmpty = true
        case "--no-default-excludes":
            disableDefaultExcludes = true
        default:
            if arg.hasPrefix("--exclude-app=") {
                let pattern = String(arg.dropFirst("--exclude-app=".count))
                if !pattern.isEmpty { customExcludes.append(pattern) }
            } else if arg.hasPrefix("--wait-dismiss="),
                      let val = Double(arg.dropFirst("--wait-dismiss=".count)), val >= 0 {
                config.waitDismissTimeout = val
            } else if arg.hasPrefix("--post-switch-delay="),
                      let val = Double(arg.dropFirst("--post-switch-delay=".count)), val >= 0 {
                config.postSwitchDelay = val
            } else if arg.hasPrefix("--timeout="),
                      let val = Double(arg.dropFirst("--timeout=".count)), val > 0 {
                config.captureTimeout = val
            } else if arg.hasPrefix("--capture-timeout="),
                      let val = Double(arg.dropFirst("--capture-timeout=".count)), val > 0 {
                config.captureTimeout = val
            } else if arg.hasPrefix("--delay="),
                      let val = Double(arg.dropFirst("--delay=".count)), val >= 0 {
                config.initialDelay = val
            }
        }
    }

    if disableDefaultExcludes {
        config.excludedApps = customExcludes
    } else if !customExcludes.isEmpty {
        config.excludedApps = SLPasteConfig.defaultTransientLaunchers + customExcludes
    }

    return ParsedCLI(config: config, showHelp: showHelp, showVersion: showVersion)
}

public let slpasteVersion = "0.1.0"

public func usageText() -> String {
    """
    slpaste \(slpasteVersion) — pbpaste for your current macOS text selection

    USAGE:
      slpaste [options]

    TARGETING & LAUNCHER OPTIONS:
      --target=auto               Launcher & TTY-aware targeting (default)
      --target=current            Capture from current frontmost app (no focus switch)
      --target=previous           Force switching away from frontmost app
      --exclude-app=<pattern>     Treat matching bundle ID / app name as transient invoker (repeatable)
      --no-default-excludes       Disable built-in transient launcher list (Raycast, Alfred, etc.)
      --restore=auto|always|never Restore focus to runner app after capture (default: auto)

    TIMING OPTIONS:
      --wait-dismiss=<sec>        Wait for transient invoker to auto-dismiss (default: 0.6)
      --post-switch-delay=<sec>   Settle delay after focus switch (default: 0.15)
      --capture-timeout=<sec>     Clipboard fallback timeout (alias: --timeout, default: 1.2)
      --delay=<sec>               Initial delay before running (default: 0)

    CAPTURE & OUTPUT OPTIONS:
      --ax-only                   Only query Accessibility API (never send Cmd+C)
      --no-ax                     Skip Accessibility API (Cmd+C clipboard fallback only)
      --fail-on-empty             Exit with code 2 when no selection is found (enables `slpaste || pbpaste`)
      -d, --debug                 Print verbose debug logs to stderr
      -v, --version               Print version
      -h, --help                  Show this help
    """
}
