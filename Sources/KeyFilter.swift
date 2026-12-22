import CoreGraphics

/// Decides what happens to each keyboard event while locked. Pure logic, no side effects.
struct KeyFilter {
    enum Verdict { case swallow, pass, unlock }

    static let unlockKey: Int64 = 32 // U (same position on QWERTY and QWERTZ)
    static let unlockMods: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand]
    static let relevant: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand, .maskShift]
    static let systemDefined: UInt32 = 14 // brightness, volume, media keys
    static let auxMouseSubtype = 7        // mouse buttons also travel as type 14

    private(set) var heldMods: CGEventFlags = []
    private(set) var armed = false

    mutating func handle(type: UInt32, keyCode: Int64, flags: CGEventFlags, subtype: Int = 0) -> Verdict {
        switch type {
        case CGEventType.flagsChanged.rawValue:
            heldMods = flags.intersection(Self.relevant)
            return .swallow
        case CGEventType.keyDown.rawValue:
            let mods = flags.intersection(Self.relevant).union(heldMods)
            armed = keyCode == Self.unlockKey && mods == Self.unlockMods
            return .swallow
        case CGEventType.keyUp.rawValue:
            // Unlock on release, so no repeated U leaks into the app behind.
            if armed && keyCode == Self.unlockKey { armed = false; return .unlock }
            return .swallow
        case Self.systemDefined:
            return subtype == Self.auxMouseSubtype ? .pass : .swallow
        default:
            return .pass
        }
    }
}
