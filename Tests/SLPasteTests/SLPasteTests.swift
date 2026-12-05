import XCTest
@testable import SLPasteCore

// MARK: - Mocks

final class NoOpSleeper: Sleeper {
    var sleepCalls: [TimeInterval] = []
    func sleep(for duration: TimeInterval) { sleepCalls.append(duration) }
}

final class MockWorkspace: WorkspaceProvider {
    var frontmostSequence: [AppInfo?] = []
    private var pollIndex = 0
    var currentFrontmost: AppInfo?
    var windowStackCandidate: AppInfo?
    var activatedPids: [pid_t] = []
    var hiddenPids: [pid_t] = []
    var restoredPids: [pid_t] = []
    var onActivate: ((pid_t) -> Void)?
    var onHide: ((pid_t) -> Void)?

    func frontmostApp() -> AppInfo? {
        if !frontmostSequence.isEmpty {
            let idx = min(pollIndex, frontmostSequence.count - 1)
            pollIndex += 1
            return frontmostSequence[idx]
        }
        return currentFrontmost
    }

    func topNonExcludedWindowApp(excludingPids: Set<pid_t>, excludingPatterns: [String]) -> AppInfo? {
        if let cand = windowStackCandidate,
           !excludingPids.contains(cand.pid),
           !cand.matches(patterns: excludingPatterns) {
            return cand
        }
        return nil
    }

    func activate(pid: pid_t) -> Bool {
        activatedPids.append(pid)
        onActivate?(pid)
        return true
    }

    func hide(pid: pid_t) -> Bool {
        hiddenPids.append(pid)
        onHide?(pid)
        return true
    }

    func unhideAndActivate(pid: pid_t) {
        restoredPids.append(pid)
    }
}

final class MockAccessibility: AccessibilityProvider {
    var trusted = true
    var selectedTextByPid: [pid_t: String] = [:]
    var queriedPids: [pid_t] = []

    func isTrusted() -> Bool { trusted }
    func selectedText(for pid: pid_t) -> String? {
        queriedPids.append(pid)
        return selectedTextByPid[pid]
    }
}

final class MockPasteboard: PasteboardProvider {
    var changeCount: Int = 1
    var items: [[String: Data]] = []
    var clearCount = 0
    var restoreCount = 0

    func setString(_ s: String) {
        items = [["public.utf8-plain-text": Data(s.utf8)]]
        changeCount += 1
    }

    func snapshot() -> [[String: Data]] { items }
    func clear() { clearCount += 1; items = []; changeCount += 1 }
    func restore(_ snapshot: [[String: Data]]) { restoreCount += 1; items = snapshot; changeCount += 1 }
    func readString() -> String? {
        guard let first = items.first, let data = first["public.utf8-plain-text"] else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

final class MockInput: InputSimulator {
    var copyCommandCount = 0
    var onCopy: (() -> Void)?
    func sendCopyCommand() { copyCommandCount += 1; onCopy?() }
}

// MARK: - Tests

final class SLPasteTests: XCTestCase {
    let appChrome = AppInfo(pid: 100, name: "Google Chrome", bundleId: "com.google.Chrome")
    let appRaycast = AppInfo(pid: 200, name: "Raycast", bundleId: "com.raycast.macos")
    let appAlfred = AppInfo(pid: 201, name: "Alfred", bundleId: "com.runningwithcrayons.Alfred")
    let appCustomPalette = AppInfo(pid: 202, name: "MyPalette", bundleId: "dev.example.mypalette")
    let appTerminal = AppInfo(pid: 300, name: "Terminal", bundleId: "com.apple.Terminal")
    let appNotes = AppInfo(pid: 400, name: "Notes", bundleId: "com.apple.Notes")

    private func fastConfig(
        targetMode: TargetMode = .auto,
        restorePolicy: RestorePolicy = .auto,
        isTTY: Bool = false,
        useAX: Bool = true,
        useClipboardFallback: Bool = true,
        failOnEmpty: Bool = false,
        waitDismissTimeout: TimeInterval = 0.25
    ) -> SLPasteConfig {
        var cfg = SLPasteConfig()
        cfg.targetMode = targetMode
        cfg.restorePolicy = restorePolicy
        cfg.isTTY = isTTY
        cfg.useAX = useAX
        cfg.useClipboardFallback = useClipboardFallback
        cfg.failOnEmpty = failOnEmpty
        cfg.waitDismissTimeout = waitDismissTimeout
        cfg.focusSwitchTimeout = 0.25
        cfg.captureTimeout = 0.25
        cfg.pollInterval = 0.05
        cfg.postSwitchDelay = 0.05
        cfg.keyDelay = 0.01
        return cfg
    }

    func testDirectCaptureWhenLauncherAlreadyDismissed() {
        let ws = MockWorkspace(); ws.currentFrontmost = appChrome
        let ax = MockAccessibility(); ax.selectedTextByPid[appChrome.pid] = "Hello Chrome"
        let pb = MockPasteboard(); pb.setString("Keep")
        let inp = MockInput()
        let app = SLPasteApp(workspace: ws, accessibility: ax, pasteboard: pb, input: inp, sleeper: NoOpSleeper())

        let res = app.run(config: fastConfig())
        XCTAssertEqual(res, SLPasteResult(text: "Hello Chrome", exitCode: 0, method: .accessibility))
        XCTAssertTrue(ws.hiddenPids.isEmpty)
        XCTAssertTrue(ws.activatedPids.isEmpty)
        XCTAssertEqual(pb.clearCount, 0)
        XCTAssertEqual(inp.copyCommandCount, 0)
    }

    func testTransientInvokerAutoDismissesAsynchronously() {
        let ws = MockWorkspace()
        ws.frontmostSequence = [appRaycast, appRaycast, appRaycast, appChrome, appChrome]
        let ax = MockAccessibility(); ax.selectedTextByPid[appChrome.pid] = "Async Dismiss"
        let app = SLPasteApp(workspace: ws, accessibility: ax, pasteboard: MockPasteboard(), input: MockInput(), sleeper: NoOpSleeper())

        let res = app.run(config: fastConfig())
        XCTAssertEqual(res, SLPasteResult(text: "Async Dismiss", exitCode: 0, method: .accessibility))
        XCTAssertTrue(ws.hiddenPids.isEmpty)
        XCTAssertTrue(ws.activatedPids.isEmpty)
        XCTAssertTrue(ws.restoredPids.isEmpty)
    }

    func testTransientInvokerZeroWaitDismissSwitchesImmediately() {
        let ws = MockWorkspace()
        ws.currentFrontmost = appAlfred
        ws.windowStackCandidate = appNotes
        ws.onActivate = { pid in if pid == self.appNotes.pid { ws.currentFrontmost = self.appNotes } }
        let ax = MockAccessibility(); ax.selectedTextByPid[appNotes.pid] = "From Notes"
        let app = SLPasteApp(workspace: ws, accessibility: ax, pasteboard: MockPasteboard(), input: MockInput(), sleeper: NoOpSleeper())

        let res = app.run(config: fastConfig(waitDismissTimeout: 0))
        XCTAssertEqual(res, SLPasteResult(text: "From Notes", exitCode: 0, method: .accessibility))
        XCTAssertEqual(ws.activatedPids, [appNotes.pid])
        XCTAssertTrue(ws.restoredPids.isEmpty)
    }

    func testCustomExcludedAppTreatedAsTransientInvoker() {
        let ws = MockWorkspace()
        ws.currentFrontmost = appCustomPalette
        ws.windowStackCandidate = appChrome
        ws.onActivate = { pid in if pid == self.appChrome.pid { ws.currentFrontmost = self.appChrome } }
        let ax = MockAccessibility(); ax.selectedTextByPid[appChrome.pid] = "Behind Custom Palette"
        let app = SLPasteApp(workspace: ws, accessibility: ax, pasteboard: MockPasteboard(), input: MockInput(), sleeper: NoOpSleeper())

        var cfg = fastConfig(waitDismissTimeout: 0)
        cfg.excludedApps.append("dev.example.mypalette")
        let res = app.run(config: cfg)
        XCTAssertEqual(res, SLPasteResult(text: "Behind Custom Palette", exitCode: 0, method: .accessibility))
        XCTAssertEqual(ws.activatedPids, [appChrome.pid])
        XCTAssertTrue(ws.restoredPids.isEmpty)
    }

    func testTransientInvokerFallbackToHideWhenWindowStackEmpty() {
        let ws = MockWorkspace()
        ws.currentFrontmost = appRaycast
        ws.windowStackCandidate = nil
        ws.onHide = { pid in if pid == self.appRaycast.pid { ws.currentFrontmost = self.appChrome } }
        let ax = MockAccessibility(); ax.selectedTextByPid[appChrome.pid] = "Hide Fallback"
        let app = SLPasteApp(workspace: ws, accessibility: ax, pasteboard: MockPasteboard(), input: MockInput(), sleeper: NoOpSleeper())

        let res = app.run(config: fastConfig(waitDismissTimeout: 0))
        XCTAssertEqual(res, SLPasteResult(text: "Hide Fallback", exitCode: 0, method: .accessibility))
        XCTAssertEqual(ws.hiddenPids, [appRaycast.pid])
        XCTAssertTrue(ws.restoredPids.isEmpty)
    }

    func testTerminalTTYSwitchesAndRestoresRunner() {
        let ws = MockWorkspace()
        ws.currentFrontmost = appTerminal
        ws.windowStackCandidate = appNotes
        ws.onActivate = { pid in if pid == self.appNotes.pid { ws.currentFrontmost = self.appNotes } }
        let ax = MockAccessibility(); ax.selectedTextByPid[appNotes.pid] = "TTY Capture"
        let app = SLPasteApp(workspace: ws, accessibility: ax, pasteboard: MockPasteboard(), input: MockInput(), sleeper: NoOpSleeper())

        let res = app.run(config: fastConfig(isTTY: true))
        XCTAssertEqual(res, SLPasteResult(text: "TTY Capture", exitCode: 0, method: .accessibility))
        XCTAssertEqual(ws.restoredPids, [appTerminal.pid])
    }

    func testRestorePolicyNeverPreventsTTYRestore() {
        let ws = MockWorkspace()
        ws.currentFrontmost = appTerminal
        ws.windowStackCandidate = appNotes
        ws.onActivate = { pid in if pid == self.appNotes.pid { ws.currentFrontmost = self.appNotes } }
        let ax = MockAccessibility(); ax.selectedTextByPid[appNotes.pid] = "No Restore"
        let app = SLPasteApp(workspace: ws, accessibility: ax, pasteboard: MockPasteboard(), input: MockInput(), sleeper: NoOpSleeper())

        let res = app.run(config: fastConfig(restorePolicy: .never, isTTY: true))
        XCTAssertEqual(res.text, "No Restore")
        XCTAssertTrue(ws.restoredPids.isEmpty)
    }

    func testClipboardFallbackPreservesMultiTypePasteboard() {
        let ws = MockWorkspace(); ws.currentFrontmost = appChrome
        let ax = MockAccessibility() // returns nil
        let pb = MockPasteboard()
        let richOriginal: [[String: Data]] = [[
            "public.utf8-plain-text": Data("Original".utf8),
            "public.rtf": Data("{\\rtf1 Original}".utf8)
        ]]
        pb.items = richOriginal
        let inp = MockInput()
        inp.onCopy = { pb.setString("Cmd+C Selection") }
        let app = SLPasteApp(workspace: ws, accessibility: ax, pasteboard: pb, input: inp, sleeper: NoOpSleeper())

        let res = app.run(config: fastConfig())
        XCTAssertEqual(res, SLPasteResult(text: "Cmd+C Selection", exitCode: 0, method: .clipboard))
        XCTAssertEqual(pb.items, richOriginal)
    }

    func testFailOnEmptyReturnsExitCode2AndRestoresClipboard() {
        let ws = MockWorkspace(); ws.currentFrontmost = appChrome
        let pb = MockPasteboard(); pb.setString("Stay Safe")
        let app = SLPasteApp(workspace: ws, accessibility: MockAccessibility(), pasteboard: pb, input: MockInput(), sleeper: NoOpSleeper())

        let res = app.run(config: fastConfig(failOnEmpty: true))
        XCTAssertEqual(res, SLPasteResult(text: nil, exitCode: 2, method: .none))
        XCTAssertEqual(pb.readString(), "Stay Safe")
    }

    func testMissingAccessibilityPermissionFailsFast() {
        let ws = MockWorkspace(); ws.currentFrontmost = appChrome
        let ax = MockAccessibility(); ax.trusted = false
        let pb = MockPasteboard(); pb.setString("Untouched")
        let inp = MockInput()
        let app = SLPasteApp(workspace: ws, accessibility: ax, pasteboard: pb, input: inp, sleeper: NoOpSleeper(), errorLogger: { _ in })

        let res = app.run(config: fastConfig())
        XCTAssertEqual(res, SLPasteResult(text: nil, exitCode: 1, method: .error))
        XCTAssertEqual(pb.clearCount, 0)
        XCTAssertEqual(inp.copyCommandCount, 0)
    }

    func testCLIArgParsing() {
        let parsed = parseCLIArgs([
            "slpaste",
            "--target=current",
            "--restore=never",
            "--exclude-app=com.custom.launcher",
            "--wait-dismiss=0.9",
            "--post-switch-delay=0.2",
            "--capture-timeout=2.5",
            "--delay=1.0",
            "--fail-on-empty",
            "--no-ax",
            "-d"
        ], isTTY: true)

        XCTAssertEqual(parsed.config.targetMode, .current)
        XCTAssertEqual(parsed.config.restorePolicy, .never)
        XCTAssertTrue(parsed.config.excludedApps.contains("com.custom.launcher"))
        XCTAssertTrue(parsed.config.excludedApps.contains("com.raycast.macos"))
        XCTAssertEqual(parsed.config.waitDismissTimeout, 0.9)
        XCTAssertEqual(parsed.config.postSwitchDelay, 0.2)
        XCTAssertEqual(parsed.config.captureTimeout, 2.5)
        XCTAssertEqual(parsed.config.initialDelay, 1.0)
        XCTAssertTrue(parsed.config.failOnEmpty)
        XCTAssertFalse(parsed.config.useAX)
        XCTAssertTrue(parsed.config.debug)
    }
}
