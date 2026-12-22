import AppKit
import SwiftUI

final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

final class Model: ObservableObject {
    @Published var trusted = AXIsProcessTrusted()
    @Published var error: String?
    @Published var held = Held()
    @Published var phase = LockPhase.locked
    @Published var start = Date()
    @Published var bounce = 0
    @Published var dark = false
    var mascot = CGRect.zero, button = CGRect.zero // in the window, from its top left
}

struct Home: View {
    @ObservedObject var model: Model
    let action: () -> Void
    var body: some View {
        HomeView(trusted: model.trusted, error: model.error, bounce: model.bounce,
                 onMascot: { model.mascot = $0 }, onButton: { model.button = $0 }, action: action)
    }
}

/// Drives LockScene from the clock, and stops redrawing once he is asleep.
struct Lock: View {
    @ObservedObject var model: Model
    let keyboard: KeyboardLayout
    let size: CGSize, button: CGPoint, home: CGRect
    let still: Bool
    let unlock: () -> Void
    var body: some View {
        TimelineView(.animation(paused: model.phase == .locked)) { now in
            LockScene(phase: model.phase, time: now.date.timeIntervalSince(model.start), held: model.held, keyboard: keyboard,
                      size: size, button: button, home: home, still: still, dark: model.dark, unlock: unlock) {
                guard model.phase == .locked else { return }
                model.dark.toggle()
                if model.dark { NSCursor.setHiddenUntilMouseMoves(true) }
            }
        }
    }
}

/// Other displays only go black.
struct Blank: View {
    @ObservedObject var model: Model
    @State private var shown = false
    var body: some View {
        Color.black.opacity(shown && model.phase != .leaving ? 1 : 0)
            .animation(.easeInOut(duration: 0.4), value: shown).animation(.easeInOut(duration: 0.4), value: model.phase)
            .onAppear { shown = true }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    var home: NSWindow!
    var overlays: [NSWindow] = []
    var filter = KeyFilter()
    var tap: CFMachPort?
    var source: CFRunLoopSource?
    var monitor: Any?

    func applicationDidFinishLaunching(_ n: Notification) {
        let content = NSHostingController(rootView: Home(model: model) { [weak self] in self?.primaryAction() })
        content.safeAreaRegions = [] // the yellow runs under the title bar, so it must not add its height
        home = NSWindow(contentViewController: content)
        home.backgroundColor = NSColor(Brand.sponge)
        home.title = "Wipe"
        home.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        home.titlebarAppearsTransparent = true
        home.titleVisibility = .hidden
        home.isMovableByWindowBackground = true
        home.appearance = NSAppearance(named: .aqua)
        if let view = home.contentViewController?.view { home.setContentSize(view.fittingSize) } // or it centres an empty window
        home.center()
        home.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = AXIsProcessTrusted()
            if now != self.model.trusted { self.model.trusted = now }
        }
        // Never stay locked behind the password screen.
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(unlockNow), name: .init("com.apple.screenIsLocked"), object: nil)
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(unlockNow), name: name, object: nil)
        }
        #if DEMO // plays the transition without blocking any keys, for checking it
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.showOverlays() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.2) { self.model.dark = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { self.model.held = Held(control: true, option: true, command: true) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 7) { self.unlock() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { NSApp.terminate(nil) }
        #endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { overlays.isEmpty }

    func primaryAction() {
        if model.trusted { lock(); return }
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    func lock() {
        guard tap == nil, overlays.isEmpty else { return }
        filter = KeyFilter()
        model.held = Held()
        let types: [UInt32] = [CGEventType.keyDown.rawValue, CGEventType.keyUp.rawValue,
                               CGEventType.flagsChanged.rawValue, KeyFilter.systemDefined]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << CGEventMask($1)) }
        guard let port = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: { _, type, event, ref in
            let app = Unmanaged<AppDelegate>.fromOpaque(ref!).takeUnretainedValue()
            return app.intercept(type, event) ? nil : Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            model.error = "macOS refused to block the keyboard. Turn Wipe off and on again under Accessibility."
            return
        }
        model.error = nil
        tap = port
        source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)

        // Backup: anything that reaches the app itself goes through the same filter.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] e in
            guard let self, let cg = e.cgEvent else { return nil }
            return self.intercept(cg.type, cg) ? nil : e
        }

        showOverlays()
    }

    func showOverlays() {
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let main = home.screen ?? NSScreen.main
        let keyboard = KeyboardLayout.current()
        model.start = Date()
        model.phase = .locking
        model.dark = false
        for screen in NSScreen.screens {
            let w = KeyWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.level = .screenSaver
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.animationBehavior = .none
            if screen == main {
                let dx = home.frame.minX - screen.frame.minX, dy = screen.frame.maxY - home.frame.maxY
                let view = NSHostingView(rootView: Lock(model: model, keyboard: keyboard, size: screen.frame.size,
                    button: CGPoint(x: model.button.midX + dx, y: model.button.midY + dy),
                    home: model.mascot.offsetBy(dx: dx, dy: dy), still: still) { [weak self] in self?.unlock() })
                view.safeAreaRegions = [] // the notch must not push the stage down
                w.contentView = view
                overlays.insert(w, at: 0)
            } else {
                w.contentView = NSHostingView(rootView: Blank(model: model))
                overlays.append(w)
            }
            w.setFrame(screen.frame, display: true)
            w.orderFrontRegardless()
        }
        overlays.first?.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        after(still ? LockScene.fade : LockScene.lockDuration) { $0.model.phase = .locked }
    }

    /// Runs once the current phase has played, unless another phase has begun.
    func after(_ seconds: Double, _ body: @escaping (AppDelegate) -> Void) {
        let start = model.start
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.model.start == start else { return }
            body(self)
        }
    }

    /// Returns true when the event must be swallowed.
    func intercept(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        let subtype = type.rawValue == KeyFilter.systemDefined ? Int(NSEvent(cgEvent: event)?.subtype.rawValue ?? 0) : 0
        defer { showHeld() }
        switch filter.handle(type: type.rawValue, keyCode: event.getIntegerValueField(.keyboardEventKeycode),
                             flags: event.flags, subtype: subtype) {
        case .pass: return false
        case .swallow: return true
        case .unlock:
            DispatchQueue.main.async { self.unlock() }
            return true
        }
    }

    func showHeld() {
        let m = filter.heldMods
        let now = Held(control: m.contains(.maskControl), option: m.contains(.maskAlternate),
                       command: m.contains(.maskCommand), u: filter.armed)
        if now != model.held { model.held = now }
    }

    /// Gives the keyboard back at once, then plays the way out.
    func unlock() {
        stopBlocking()
        guard !overlays.isEmpty, model.phase != .leaving else { return }
        home.makeKeyAndOrderFront(nil)
        model.start = Date()
        model.phase = .leaving
        model.dark = false
        after(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? LockScene.fade : LockScene.leaveDuration) {
            $0.closeOverlays()
            $0.model.bounce += 1
        }
    }

    /// For the password screen and sleep: no animation in the way.
    @objc func unlockNow() {
        stopBlocking()
        closeOverlays()
    }

    func stopBlocking() {
        if let port = tap {
            CGEvent.tapEnable(tap: port, enable: false)
            if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
            CFMachPortInvalidate(port)
        }
        tap = nil; source = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    func closeOverlays() {
        overlays.forEach { $0.close() }
        overlays = []
        model.start = Date()
        model.phase = .locked
        model.held = Held()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
let menu = NSMenu(), item = NSMenuItem(), sub = NSMenu()
sub.addItem(withTitle: "Quit Wipe", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
item.submenu = sub; menu.addItem(item); app.mainMenu = menu
app.run()
