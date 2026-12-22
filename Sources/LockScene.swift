import SwiftUI

/// Which unlock keys are held right now.
struct Held: Equatable {
    var control = false, option = false, command = false, u = false
    var all: Bool { control && option && command }
    var count: Int { [control, option, command].filter { $0 }.count }
    func on(_ name: String) -> Bool { name == "control" ? control : name == "option" ? option : command }
}

/// CSS cubic-bezier.
struct Ease {
    let a, b, c, d: Double
    static let iris = Ease(a: 0.7, b: 0, c: 0.2, d: 1)
    static let house = Ease(a: 0.16, b: 1, c: 0.3, d: 1)
    static let spring = Ease(a: 0.34, b: 1.56, c: 0.64, d: 1)
    static let easeIn = Ease(a: 0.42, b: 0, c: 1, d: 1)
    static let linear = Ease(a: 0, b: 0, c: 1, d: 1)
    func callAsFunction(_ x: Double) -> Double {
        if x <= 0 { return 0 }; if x >= 1 { return 1 }
        func f(_ p: Double, _ q: Double, _ t: Double) -> Double { 3 * p * t * (1 - t) * (1 - t) + 3 * q * t * t * (1 - t) + t * t * t }
        var lo = 0.0, hi = 1.0
        for _ in 0..<30 { let m = (lo + hi) / 2; if f(a, c, m) < x { lo = m } else { hi = m } }
        return f(b, d, (lo + hi) / 2)
    }
}

enum LockPhase { case locking, locked, leaving }

struct Iris: Shape {
    let center: CGPoint, radius: CGFloat
    func path(in r: CGRect) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}

struct IsoReturn: Shape {
    func path(in r: CGRect) -> Path {
        let k = r.width / 80
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * k, y: r.minY + y * k) }
        var s = Path()
        s.move(to: p(16, 0)); s.addLine(to: p(64, 0)); s.addQuadCurve(to: p(80, 16), control: p(80, 0))
        s.addLine(to: p(80, 152)); s.addQuadCurve(to: p(64, 168), control: p(80, 168))
        s.addLine(to: p(38, 168)); s.addQuadCurve(to: p(22, 152), control: p(22, 168))
        s.addLine(to: p(22, 87)); s.addQuadCurve(to: p(15, 80), control: p(22, 80))
        s.addLine(to: p(16, 80)); s.addQuadCurve(to: p(0, 64), control: p(0, 80))
        s.addLine(to: p(0, 16)); s.addQuadCurve(to: p(16, 0), control: p(0, 0))
        return s
    }
}

/// The whole lock screen as a function of time, drawn on a 1440 × 900 stage scaled to the display.
struct LockScene: View {
    static let lockDuration = 2.72, wakeDuration = 1.4, leaveDuration = wakeDuration + 0.86, fade = 0.2
    var phase: LockPhase
    var time: Double
    var held = Held()
    var keyboard: KeyboardLayout
    var size: CGSize
    var button: CGPoint // where the black opens
    var home: CGRect    // the mascot in the window, where it closes
    var still = false   // Reduce Motion
    var dark = false    // everything black, for cleaning the screen
    var unlock: () -> Void = {}
    var toggleDark: () -> Void = {}

    private var k: CGFloat { min(size.width / 1440, size.height / 900) }
    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: (x - 720) * k + size.width / 2, y: (y - 450) * k + size.height / 2) }
    /// Progress while locking (1 afterwards) and while leaving (0 before).
    private func into(_ delay: Double, _ d: Double, _ e: Ease = .linear) -> Double { phase == .locking && !still ? e((time - delay) / d) : 1 }
    private func out(_ delay: Double, _ d: Double, _ e: Ease = .linear) -> Double { phase == .leaving && !still ? e((time - Self.wakeDuration - delay) / d) : 0 }
    /// Keyframes (time, value) of the wake-up that plays before he leaves, eased between each pair.
    private func waking(_ rest: Double, _ f: [(Double, Double)]) -> Double {
        guard phase == .leaving, !still, let first = f.first, let last = f.last else { return rest }
        if time <= first.0 { return first.1 }
        for (a, b) in zip(f, f.dropFirst()) where time < b.0 {
            let x = (time - a.0) / (b.0 - a.0)
            return a.1 + (b.1 - a.1) * x * x * (3 - 2 * x)
        }
        return last.1
    }
    private func mix(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * t }
    private func mix(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint { CGPoint(x: mix(a.x, b.x, t), y: mix(a.y, b.y, t)) }
    /// All three keys are held: he is still asleep, waiting for the tap.
    private var ready: Bool { held.all && phase == .locked }
    /// Black, unless all three keys are held: then he shows, ready for the tap.
    private var black: Bool { dark && phase == .locked && !held.all }
    private var stir: Int { phase == .locked ? held.count : 0 }

    var body: some View {
        let gone = out(0, 0.22, .easeIn)
        let reach = hypot(size.width, size.height)
        ZStack {
            Color.black // stays black so dust shows up
            Group { header; keys; mouse }
                .scaleEffect(1 - 0.02 * gone).opacity(1 - gone)
            pod
            mascot
            snooze
            sparks
            Color.black.opacity(black ? 1 : 0).allowsHitTesting(black)
                .animation(.easeInOut(duration: still ? 0 : 0.35), value: black)
            moon.opacity(1 - gone)
        }
        .foregroundStyle(.white)
        .frame(width: size.width, height: size.height)
        .clipShape(Iris(center: phase == .leaving ? CGPoint(x: home.midX, y: home.midY) : button,
                        radius: phase == .locked || still ? reach * 2
                              : phase == .locking ? reach * 1.3 * into(0, 0.56, .iris) : reach * 1.3 * (1 - out(0.24, 0.62, .iris))))
        .opacity(still ? (phase == .locking ? min(1, time / Self.fade) : phase == .leaving ? max(0, 1 - time / Self.fade) : 1) : 1)
    }

    private var header: some View {
        let p = into(1.86, 0.42, .house), u = keyboard.unlockLabel
        return VStack(spacing: 8 * k) {
            let up = waking(0, [(0.78, 0), (0.94, 1)])
            ZStack {
                Text("Your keys are asleep. Happy cleaning!").opacity(waking(1, [(0.62, 1), (0.76, 0)]))
                Text("Good morning").scaleEffect(0.94 + 0.06 * up).opacity(up)
            }
            .font(Brand.type(38 * k, 800)).frame(height: 46 * k)
            Text(held.all ? "Now tap \(u)" : "Hold ⌃ ⌥ ⌘ and tap \(u) to wake them")
                .font(Brand.type(18 * k, 500)).foregroundStyle(Color(white: 0.7)).frame(height: 24 * k)
                .opacity(waking(1, [(0, 1), (0.15, 0)]))
        }
        .position(pt(720, 137 + 10 * (1 - p))).opacity(p)
    }

    private var mouse: some View {
        Button(action: unlock) {
            Text("Unlock with the mouse").font(Brand.type(15 * k, 600)).foregroundStyle(Color(white: 0.7))
                .padding(12 * k).contentShape(Rectangle())
        }
        .buttonStyle(Press()).position(pt(720, 793)).opacity(into(2.3, 0.3))
    }

    /// The one thing left when the screen is off. Mouse only, so wiping the keys cannot press it.
    private var moon: some View {
        Button(action: toggleDark) {
            HStack(spacing: 14 * k) {
                Text("Need to clean your screen too?\nTurn the lights off").multilineTextAlignment(.trailing).font(Brand.type(15 * k, 600)).foregroundStyle(Color(white: 0.7)).opacity(black ? 0 : 1)
                RoundedRectangle(cornerRadius: 12 * k, style: .continuous).fill(Color(white: black ? 0.045 : 0.11))
                    .frame(width: 56 * k, height: 56 * k)
                    .overlay { Image(systemName: "moon.fill").font(.system(size: 22 * k)).foregroundStyle(black ? Color(white: 0.26) : Brand.sponge) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .accessibilityLabel(dark ? "Turn the lights on" : "Turn the lights off")
        .animation(.easeInOut(duration: still ? 0 : 0.35), value: black)
        .padding(32 * k).frame(width: size.width, height: size.height, alignment: .bottomTrailing)
        .opacity(into(2.3, 0.3))
    }

    private var keys: some View {
        ForEach(keyboard.keys) { key in
            let c = CGPoint(x: 86 + key.rect.midX, y: 219 + key.rect.midY)
            let p = into(1.78 + hypot(c.x - 786, c.y - 435) * 0.00055, 0.42, .house)
            let t0 = 0.88 + hypot(c.x - 786, c.y - 435) * 0.0005 // the others stir as he opens his eyes
            let ripple = waking(0, [(t0, 0), (t0 + 0.09, 1), (t0 + 0.24, 0)])
            cap(key).frame(width: key.rect.width * k, height: key.rect.height * k)
                .brightness(0.16 * ripple)
                .scaleEffect(0.92 + 0.08 * p).opacity(p).position(pt(c.x, c.y + 10 * (1 - p) - 7 * ripple))
        }
    }

    @ViewBuilder private func cap(_ key: KeyboardLayout.Key) -> some View {
        let face = Color(white: 0.09), text = Color(white: 0.34)
        switch key.kind {
        case .isoReturn:
            IsoReturn().fill(face).overlay {
                Text("↩").font(Brand.type(24 * k, 500)).foregroundStyle(text).offset(x: 10 * k)
            }
        case .mod(let name):
            let on = held.on(name) && phase != .leaving
            let shape = RoundedRectangle(cornerRadius: 16 * k, style: .continuous)
            shape.fill(on ? Brand.sponge : Color(red: 0.17, green: 0.165, blue: 0.14))
                .overlay(shape.strokeBorder(Brand.sponge, lineWidth: 2 * k))
                .overlay {
                    VStack(spacing: 2 * k) {
                        Text(key.label).font(Brand.type(25 * k, 700)).frame(height: 30 * k)
                        Text(name).font(Brand.type(13 * k, 600)).frame(height: 16 * k)
                    }
                    .foregroundStyle(on ? Brand.ink : Brand.sponge)
                }
                .offset(y: on ? 3 * k : 0)
                .animation(.easeOut(duration: 0.08), value: on)
        case .plain, .small, .half:
            let half = key.rect.height < 80
            RoundedRectangle(cornerRadius: (half ? 11 : 16) * k, style: .continuous).fill(face).overlay {
                Text(key.label).font(Brand.type((half ? 15 : key.rect.minY == 0 || key.label == "fn" ? 14 : 20) * k, 500)).foregroundStyle(text)
            }
        }
    }

    @ViewBuilder private var pod: some View {
        if phase == .locking && !still {
            let p = into(0.38, 0.42, .house), q = into(1.5, 0.22, .easeIn)
            HStack(spacing: 0) {
                Text("Awake").frame(maxWidth: .infinity)
                Text("Asleep").frame(maxWidth: .infinity)
            }
            .font(Brand.type(40 * k, 700)).tracking(-0.8 * k).foregroundStyle(Color(white: 0.54))
            .padding(8 * k).frame(width: 432 * k, height: 144 * k)
            .background(Color(white: 0.11), in: Capsule())
            .blur(radius: 8 * k * (1 - p)).scaleEffect((0.9 + 0.1 * p) * (1 - 0.04 * q)).opacity(p * (1 - q))
            .position(pt(720, 450))
        }
    }

    /// He is the knob of the switch, then the unlock key, then the mascot in the window again.
    private var mascot: some View {
        let rise = into(0.38, 0.42, .house), slide = into(0.86, 0.46, .spring), fly = into(1.5, 0.62, .iris)
        let back = out(0.06, 0.56, .iris)
        let spot = mix(mix(pt(616, 450), pt(824, 450), slide), pt(786, 435), fly)
        let shut = phase == .leaving ? 1.0 : phase == .locking ? 1 - into(1.04, 0.09) : 0
        // He pops up, yawns and stretches, opens one eye, then the other, blinks and hops.
        let left = waking(shut, [(0.76, 0), (0.80, 1), (1.04, 1), (1.07, 0), (1.10, 0), (1.13, 1)])
        let right = waking(shut, [(0.90, 0), (0.94, 1), (1.04, 1), (1.07, 0), (1.10, 0), (1.13, 1)])
        let yawn = waking(0, [(0.30, 0), (0.46, 1), (0.62, 1), (0.74, 0)])
        let hop = waking(0, [(0, 0), (0.12, -16), (0.26, 0), (1.16, 0), (1.27, -14), (1.4, 0)])
        let sx = waking(1, [(0, 0.9), (0.10, 0.93), (0.26, 1.10), (0.38, 1), (0.60, 0.94), (0.74, 1.05), (0.84, 1), (1.08, 1), (1.16, 1.06), (1.26, 0.95), (1.4, 1)])
        let sy = waking(1, [(0, 0.9), (0.10, 1.10), (0.26, 0.88), (0.38, 1), (0.60, 1.15), (0.74, 0.93), (0.84, 1), (1.08, 1), (1.16, 0.92), (1.26, 1.08), (1.4, 1)])
        let glow = ready ? 1 : waking(0, [(0, held.all ? 1 : 0), (0.3, 0)])
        let side = mix(mix(128 * k, 80 * k, fly), home.width, back)
        return Keycap(size: side, awake: left, right: right, yawn: yawn, label: keyboard.unlockLabel,
                      legend: into(1.9, 0.2) * (1 - out(0.06, 0.12)), pill: 1 - fly,
                      drop: into(1.82, 0.3, .house) * (1 - out(0.12, 0.24, .house)))
            .background {
                RoundedRectangle(cornerRadius: side * 0.29, style: .continuous).fill(Brand.sponge)
                    .padding(-4 * k).opacity(glow).scaleEffect(0.92 + 0.08 * glow)
            }
            .modifier(Breathe(on: phase == .locked && stir == 0 && !still))
            .modifier(Wiggle(stir: still ? 0 : stir))
            .scaleEffect(x: sx, y: sy, anchor: .bottom).offset(y: hop * k)
            .scaleEffect(held.u && phase == .locked ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: ready)
            .animation(.easeOut(duration: 0.09), value: held.u)
            .blur(radius: 8 * k * (1 - rise)).opacity(rise)
            .position(mix(spot, CGPoint(x: home.midX, y: home.midY), back))
    }

    /// The z's swell while keys are held, and pop when he is woken.
    private var snooze: some View {
        ForEach(0..<2, id: \.self) { i in
            let p = into(2.14 + Double(i) * 0.14, 0.42, .spring)
            let full = held.count == 3 ? 1.5 : held.count > i ? 1.3 : 1
            let t0 = Self.pops[i]
            Text("z").font(Brand.type((i == 0 ? 22 : 32) * k, 800)).foregroundStyle(Brand.sponge)
                .modifier(Quiver(on: ready && !still))
                .scaleEffect((0.6 + 0.4 * p) * (phase == .locked ? full : waking(1, [(t0, full), (t0 + 0.08, full + 0.6)])))
                .opacity(phase == .leaving && (still || time > t0 + 0.08) ? 0 : min(1, p))
                .animation(.spring(duration: 0.3, bounce: 0.5), value: stir)
                .position(pt((i == 0 ? 839 : 858) - 8 * (1 - p), (i == 0 ? 393 : 371) + 10 * (1 - p)))
        }
        .accessibilityHidden(true)
    }

    private static let pops = [0.0, 0.1]
    private static let stars: [(x: CGFloat, y: CGFloat, size: CGFloat, white: Bool)] =
        [(-98, -52, 46, false), (-52, -112, 26, true), (24, -122, 54, false), (92, -88, 30, true), (118, -14, 42, false), (-120, 24, 24, true)]

    /// Droplets where the z's pop, action lines when his eyes open, stars around his hop.
    @ViewBuilder private var sparks: some View {
        if phase == .leaving && !still {
            ForEach(0..<2, id: \.self) { i in
                let c = i == 0 ? CGPoint(x: 839, y: 393) : CGPoint(x: 858, y: 371), r: CGFloat = i == 0 ? 40 : 56
                burst(at: c, from: Self.pops[i] + 0.06, lasting: 0.55, count: 8, inner: 10, outer: r) { s in
                    Circle().frame(width: 11 * s * k, height: 11 * s * k)
                }
            }
            burst(at: CGPoint(x: 786, y: 435), from: 0.90, lasting: 0.62, count: 12, inner: 62, outer: 112) { s in
                Capsule().frame(width: 7 * k, height: 32 * s * k)
            }
            ForEach(0..<Self.stars.count, id: \.self) { i in
                let s = Self.stars[i], q = (time - 1.16 - Double(i) * 0.05) / 0.75
                if q > 0 && q < 1 {
                    Sparkle().fill(s.white ? .white : Brand.sponge).frame(width: s.size * k, height: s.size * k)
                        .rotationEffect(.degrees(-30 + 60 * q)).scaleEffect(sin(.pi * pow(q, 0.6)))
                        .position(pt(786 + s.x * (0.8 + 0.2 * q), 435 + s.y * (0.8 + 0.2 * q)))
                }
            }
        }
    }

    @ViewBuilder private func burst<V: View>(at c: CGPoint, from t0: Double, lasting d: Double, count: Int, inner: CGFloat, outer: CGFloat,
                                             @ViewBuilder piece: @escaping (Double) -> V) -> some View {
        let q = (time - t0) / d
        if q > 0 && q < 1 {
            let r = mix(inner, outer, Ease.house(q)), full = 1 - max(0, q - 0.4) / 0.6 // hold, then shrink away
            ForEach(0..<count, id: \.self) { n in
                let a = (Double(n) + 0.5) / Double(count) * 2 * .pi
                piece(full).foregroundStyle(Brand.sponge).rotationEffect(.radians(a + .pi / 2)).position(pt(c.x + cos(a) * r, c.y + sin(a) * r))
            }
        }
    }
}

/// A four-pointed star.
struct Sparkle: Shape {
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY), w = r.width * 0.12
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: c.y), control: CGPoint(x: c.x + w, y: c.y - w))
        p.addQuadCurve(to: CGPoint(x: c.x, y: r.maxY), control: CGPoint(x: c.x + w, y: c.y + w))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: c.y), control: CGPoint(x: c.x - w, y: c.y + w))
        p.addQuadCurve(to: CGPoint(x: c.x, y: r.minY), control: CGPoint(x: c.x - w, y: c.y - w))
        return p
    }
}

/// About to pop.
struct Quiver: ViewModifier {
    let on: Bool
    @State private var side = false
    func body(content: Content) -> some View {
        content.rotationEffect(.degrees(side ? 7 : on ? -7 : 0))
            .onChange(of: on, initial: true) {
                withAnimation(on ? .linear(duration: 0.07).repeatForever(autoreverses: true) : .easeOut(duration: 0.1)) { side = on }
            }
    }
}

/// A sleepy shuffle each time another key is held.
struct Wiggle: ViewModifier {
    let stir: Int
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: stir) { $0.rotationEffect(.degrees($1), anchor: .bottom) } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(-7, duration: 0.09)
                CubicKeyframe(6, duration: 0.11)
                CubicKeyframe(-3, duration: 0.11)
                CubicKeyframe(0, duration: 0.13)
            }
        }
    }
}

struct Breathe: ViewModifier {
    let on: Bool
    @State private var full = false
    func body(content: Content) -> some View {
        content.scaleEffect(full ? 1.035 : 1)
            .onChange(of: on, initial: true) {
                withAnimation(on ? .easeInOut(duration: 2.2).repeatForever(autoreverses: true) : .easeOut(duration: 0.12)) { full = on }
            }
    }
}
