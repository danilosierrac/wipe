import AppKit
import Carbon
import IOKit

/// The keyboard as it is printed on this Mac, in units of an 88 px pitch.
struct KeyboardLayout {
    struct Key: Identifiable {
        enum Kind { case plain, small, half, mod(String), isoReturn }
        let id: Int
        let label: String
        let rect: CGRect
        let kind: Kind
    }
    var keys: [Key] = []
    var unlockLabel = "U"
    static let size = CGSize(width: 1268, height: 520)
    static let unlockRect = CGRect(x: 7.5 * 88, y: 176, width: 80, height: 80) // same place on ANSI and ISO

    static func current() -> KeyboardLayout {
        let type = LMGetKbdType()
        let iso = KBGetLayoutType(Int16(type)) == OSType(kKeyboardISO)
        return KeyboardLayout(iso: iso, label: labels(type: UInt32(type)))
    }

    init(iso: Bool, label: (Int) -> String) {
        unlockLabel = label(Int(KeyFilter.unlockKey))
        typealias K = (String, CGFloat, Key.Kind)
        func codes(_ c: [Int]) -> [K] { c.map { (label($0), 1, .plain) } }
        let digits = [18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24]
        let top = [12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30]
        let home = [0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39]
        let low = [6, 7, 8, 9, 11, 45, 46, 43, 47, 44]
        let rows: [[K]] = [
            [("esc", 1.5, .small)] + (1...12).map { ("F\($0)", 1, .small) } + [("", 1, .plain)],
            codes([iso ? 10 : 50] + digits) + [("⌫", 1.5, .plain)],
            [("⇥", 1.5, .plain)] + codes(top) + (iso ? [] : codes([42])),
            [("⇪", 1.75, .plain)] + codes(home) + (iso ? codes([42]) : [("↩", 1.75, .plain)]),
            [("⇧", iso ? 1.25 : 2.25, .plain)] + (iso ? codes([50]) : []) + codes(low) + [("⇧", 2.25, .plain)],
            [("fn", 1, .small), ("⌃", 1, .mod("control")), ("⌥", 1, .mod("option")), ("⌘", 1.25, .mod("command")),
             ("", 5, .plain), ("⌘", 1.25, .plain), ("⌥", 1, .plain)],
        ]
        func add(_ l: String, _ r: CGRect, _ k: Key.Kind) { keys.append(Key(id: keys.count, label: l, rect: r, kind: k)) }
        for (r, row) in rows.enumerated() {
            var x: CGFloat = 0
            for (l, u, kind) in row {
                let rect = CGRect(x: x * 88, y: CGFloat(r) * 88, width: u * 88 - 8, height: 80)
                if rect != Self.unlockRect { add(l, rect, kind) } // the mascot is that key
                x += u
            }
        }
        for (l, x, y) in [("◂", 1012, 482), ("▴", 1100, 440), ("▾", 1100, 482), ("▸", 1188, 482)] as [(String, CGFloat, CGFloat)] {
            add(l, CGRect(x: x, y: y, width: 80, height: 38), .half)
        }
        if iso { add("", CGRect(x: 1188, y: 176, width: 80, height: 168), .isoReturn) }
    }

    /// Prefers what is printed on the keys (the built-in keyboard's language) over the selected input source.
    private static func labels(type: UInt32) -> (Int) -> String {
        let ids = ["German": "German", "French": "French", "Spanish": "Spanish-ISO", "Italian": "Italian-Pro", "British": "British",
                   "Portuguese": "Portuguese", "Swedish": "Swedish-Pro", "Danish": "Danish", "Norwegian": "Norwegian",
                   "Dutch": "Dutch", "Swiss": "SwissGerman", "Turkish": "Turkish-QWERTY-PC"]
        var source: TISInputSource?
        if let id = printedLanguage().flatMap({ ids[$0] }) {
            let filter = [kTISPropertyInputSourceID as String: "com.apple.keylayout.\(id)"] as CFDictionary
            source = (TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource])?.first
        }
        let chosen = source ?? TISCopyCurrentKeyboardLayoutInputSource().takeRetainedValue()
        guard let raw = TISGetInputSourceProperty(chosen, kTISPropertyUnicodeKeyLayoutData) else { return { $0 == 32 ? "U" : "" } }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return { code in
            var dead: UInt32 = 0, n = 0
            var out = [UniChar](repeating: 0, count: 4)
            _ = data.withUnsafeBytes {
                UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(code), UInt16(kUCKeyActionDisplay), 0,
                               type, OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &n, &out)
            }
            let s = String(utf16CodeUnits: out, count: n)
            return s == "ß" ? s : s.uppercased()
        }
    }

    private static func printedLanguage() -> String? {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleHIDKeyboardEventDriverV2"), &it) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(it) }
        while case let s = IOIteratorNext(it), s != 0 {
            defer { IOObjectRelease(s) }
            if let v = IORegistryEntrySearchCFProperty(s, kIOServicePlane, "KeyboardLanguage" as CFString, nil,
                                                       IOOptionBits(kIORegistryIterateRecursively)) as? String { return v }
        }
        return nil
    }
}
