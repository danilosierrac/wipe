import AppKit
import SwiftUI

var failed = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", name); if !ok { failed += 1 } }
let down = CGEventType.keyDown.rawValue, up = CGEventType.keyUp.rawValue, mod = CGEventType.flagsChanged.rawValue
let combo = KeyFilter.unlockMods
var f = KeyFilter()
check("every key swallowed, any modifiers", (0..<128).allSatisfy { k in
    [CGEventFlags(), .maskCommand, .maskShift, [.maskCommand, .maskAlternate], combo.union(.maskShift)].allSatisfy {
        f.handle(type: down, keyCode: Int64(k), flags: $0) == .swallow && f.handle(type: up, keyCode: Int64(k), flags: $0) == .swallow } })
check("other keys with unlock modifiers swallowed", (0..<128).filter { $0 != 32 }.allSatisfy {
    f.handle(type: down, keyCode: Int64($0), flags: combo) == .swallow && f.handle(type: up, keyCode: Int64($0), flags: combo) == .swallow })
check("combo down swallowed", f.handle(type: down, keyCode: 32, flags: combo) == .swallow)
check("combo release unlocks", f.handle(type: up, keyCode: 32, flags: combo) == .unlock)
f = KeyFilter()
check("modifier press swallowed", f.handle(type: mod, keyCode: 55, flags: combo) == .swallow)
_ = f.handle(type: down, keyCode: 32, flags: [])
check("unlocks from tracked modifiers; caps lock ignored", f.handle(type: up, keyCode: 32, flags: .maskAlphaShift) == .unlock)
f = KeyFilter()
_ = f.handle(type: down, keyCode: 32, flags: combo.union(.maskAlphaShift))
check("works with caps lock on", f.handle(type: up, keyCode: 32, flags: []) == .unlock)
check("media keys swallowed", f.handle(type: 14, keyCode: 0, flags: [], subtype: 8) == .swallow)
check("mouse buttons pass", f.handle(type: 14, keyCode: 0, flags: [], subtype: 7) == .pass)

@MainActor func png<V: View>(_ v: V, _ path: String) {
    let r = ImageRenderer(content: v)
    guard let t = r.nsImage?.tiffRepresentation, let d = NSBitmapImageRep(data: t)?.representation(using: .png, properties: [:]) else { return check("render \(path)", false) }
    try! d.write(to: URL(fileURLWithPath: path))
}
let out = CommandLine.arguments[1]
Brand.fontURL = URL(fileURLWithPath: "Fonts/AlloVariable.ttf")
check("Allo loads from its file", Brand.hasAllo)
let kb = KeyboardLayout.current()
print("     keyboard:", kb.keys.map(\.label).joined(separator: " "), "| unlock key:", kb.unlockLabel)
for iso in [true, false] {
    let l = KeyboardLayout(iso: iso) { "\($0)" }
    check("\(iso ? "ISO" : "ANSI") rows end flush, unlock spot empty", [0, 88, 176, 264, 352].allSatisfy { y in
        l.keys.filter { $0.rect.minY <= y && $0.rect.maxY > y }.map(\.rect.maxX).max() == 1268 }
        && !l.keys.contains { $0.rect.intersects(KeyboardLayout.unlockRect) })
}
check("easing runs 0 to 1, spring overshoots", Ease.iris(0) == 0 && Ease.iris(1) == 1 && Ease.spring(0.6) > 1)
@MainActor func scene(_ p: LockPhase, _ t: Double, _ h: Held = Held(), kb k: KeyboardLayout) -> some View {
    LockScene(phase: p, time: t, held: h, keyboard: k, size: CGSize(width: 1440, height: 900), button: CGPoint(x: 720, y: 602),
              home: CGRect(x: 662, y: 321, width: 116, height: 116)).background(Color(white: 0.85))
}
MainActor.assumeIsolated {
    png(IconView(), out + "/icon.png")
    let all = Held(control: true, option: true, command: true)
    let shots: [(String, LockPhase, Double, Held)] = [("a", .locking, 0.2, Held()), ("b", .locking, 0.82, Held()), ("c", .locking, 1.32, Held()),
        ("d", .locking, 1.83, Held()), ("e", .locking, 2.05, Held()), ("f", .locked, 0, Held()), ("g", .locked, 0, all), ("h", .leaving, 2.0, all), ("i", .leaving, 2.1, all)]
    png(VStack(spacing: 12) { ForEach(0..<3) { r in HStack(spacing: 12) { ForEach(0..<3) { c in
        let s = shots[r * 3 + c]
        scene(s.1, s.2, s.3, kb: kb).scaleEffect(0.4).frame(width: 576, height: 360)
    } } } }.padding(12).background(.white), out + "/frames.png")
    png(scene(.locked, 0, kb: kb), out + "/locked.png")
    let dark = LockScene(phase: .locked, time: 0, keyboard: kb, size: CGSize(width: 1440, height: 900), button: .zero, home: .zero, dark: true)
    png(dark, out + "/dark.png")
    let shot = NSBitmapImageRep(data: ImageRenderer(content: dark).nsImage!.tiffRepresentation!)!
    var lit = 0, moon = 0
    for y in stride(from: 0, to: shot.pixelsHigh, by: 3) { for x in stride(from: 0, to: shot.pixelsWide, by: 3) {
        guard let c = shot.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), max(c.redComponent, c.greenComponent, c.blueComponent) > 0.004 else { continue }
        if x * 1440 / shot.pixelsWide > 1340 && y * 900 / shot.pixelsHigh > 800 { moon += 1 } else { lit += 1 }
    } }
    check("screen off is pure black, except the moon key", lit == 0 && moon > 0)
    let wake: [Double] = [0.05, 0.13, 0.22, 0.55, 0.84, 0.97, 1.04, 1.12, 1.26, 1.36, 1.5, 1.65]
    png(VStack(spacing: 8) { ForEach(0..<3) { r in HStack(spacing: 8) { ForEach(0..<4) { c in
        scene(.leaving, wake[r * 4 + c], all, kb: kb).offset(x: -66, y: 100).frame(width: 520, height: 420).clipped()
    } } } }.padding(8).background(.white), out + "/wake.png")
    png(scene(.locked, 0, all, kb: KeyboardLayout(iso: false) { ["`","","","","","","","","","","","",""].indices.contains($0) ? "x" : "y" }), out + "/ansi.png")
    png(HomeView(trusted: true, error: nil) {}, out + "/home.png")
}
exit(failed == 0 ? 0 : 1)
