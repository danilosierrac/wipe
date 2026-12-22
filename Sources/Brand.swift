import SwiftUI
import CoreText

enum Brand {
    static let sponge = Color(red: 1.00, green: 0.82, blue: 0.18)
    static let ink = Color(red: 0.10, green: 0.10, blue: 0.13)
    static let keySide = Color(red: 0.80, green: 0.82, blue: 0.87)
    static let spongeTop = Color(red: 1.00, green: 0.87, blue: 0.38)
    static let spongeSide = Color(red: 0.93, green: 0.70, blue: 0.08)

    /// Allo by Josh Puckett (SIL Open Font License), read straight from the app bundle.
    static var fontURL = Bundle.main.url(forResource: "AlloVariable", withExtension: "ttf")
    private static let allo: CTFontDescriptor? = fontURL.flatMap {
        (CTFontManagerCreateFontDescriptorsFromURL($0 as CFURL) as? [CTFontDescriptor])?.first
    }
    static var hasAllo: Bool { allo != nil }
    private static func tag(_ s: String) -> NSNumber { NSNumber(value: s.utf8.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }) }

    static func type(_ size: CGFloat, _ weight: Int = 600) -> Font {
        guard let allo else { return .system(size: size, weight: weight > 650 ? .heavy : .medium, design: .rounded) }
        let axes: [NSNumber: NSNumber] = [tag("wght"): NSNumber(value: weight), tag("ROND"): 100,
                                          tag("opsz"): NSNumber(value: Double(min(32, max(9, size))))]
        let d = CTFontDescriptorCreateCopyWithAttributes(allo, [kCTFontVariationAttribute: axes] as CFDictionary)
        return Font(CTFontCreateWithFontDescriptor(d, size, nil))
    }
}

/// A downward curve: closed eyelid or smile.
struct Curve: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.midX, y: r.maxY * 2))
        return p
    }
}

/// The mascot: one keycap. `awake` and `legend` run from 0 to 1 so the transition can move them.
struct Keycap: View {
    var size: CGFloat
    var awake: Double = 0
    var right: Double? = nil // the right eye, when it opens later than the left
    var yawn: Double = 0
    var blank = false // a yellow neighbour without a face
    var label = ""
    var legend: Double = 0
    var pill: Double = 0 // 1 is the knob of a switch: wide, round, all white
    var drop: Double = 0 // how far the face has moved down to make room for the letter
    var body: some View {
        let line = StrokeStyle(lineWidth: size * 0.042, lineCap: .round)
        let width = size * (1 + 0.625 * pill), key = 1 - pill
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: size * (0.24 + 0.26 * pill), style: pill > 0 ? .circular : .continuous).fill(blank ? Brand.spongeSide : Brand.keySide)
            RoundedRectangle(cornerRadius: size * (0.21 + 0.29 * pill), style: pill > 0 ? .circular : .continuous).fill(blank ? Brand.spongeTop : .white)
                .frame(width: width - size * 0.14 * key, height: size * (1 - 0.20 * key))
                .overlay {
                    if !blank {
                        VStack(spacing: size * 0.075) {
                            HStack(spacing: size * 0.19) { eye(line, awake); eye(line, right ?? awake) }
                            Curve().stroke(style: line).frame(width: size * 0.11, height: size * 0.035).opacity(yawn > 0.15 ? 0 : 1)
                                .overlay { Ellipse().frame(width: size * (0.07 + 0.08 * yawn), height: size * (0.04 + 0.15 * yawn))
                                    .offset(y: size * 0.05 * yawn).opacity(yawn > 0.15 ? 1 : 0) }
                        }
                        .offset(y: size * (0.03 + 0.06 * drop))
                    }
                }
                .overlay(alignment: .top) {
                    if !label.isEmpty { Text(label).font(Brand.type(size * 0.21, 800)).opacity(legend).offset(y: size * 0.04) }
                }
                .foregroundStyle(Brand.ink)
                .padding(.top, size * 0.04 * key)
        }
        .frame(width: width, height: size)
        .accessibilityHidden(true)
    }
    private func eye(_ line: StrokeStyle, _ awake: Double) -> some View {
        ZStack {
            Circle().frame(width: size * 0.105, height: size * 0.105).opacity(awake)
            Curve().stroke(style: line).frame(width: size * 0.15, height: size * 0.045).opacity(1 - awake)
        }
        .frame(width: size * 0.15, height: size * 0.11)
    }
}

/// The mascot at the centre of a faint staggered keyboard that fades out around him.
struct KeyField: View {
    var size: CGFloat
    var awake = false
    var ghost = 0.42
    var reach: CGFloat = 1.75
    var body: some View {
        let pitch = size * 1.07
        ZStack {
            ZStack { ForEach(-2...2, id: \.self) { row in
                ForEach(-2...2, id: \.self) { col in
                    if row != 0 || col != 0 {
                        Keycap(size: size, blank: true)
                            .offset(x: (CGFloat(col) + CGFloat(row) * 0.3) * pitch, y: CGFloat(row) * pitch)
                    }
                }
            } }
            .frame(width: size * 6, height: size * 6)
            .mask(RadialGradient(colors: [.black, .black.opacity(0)], center: .center,
                                 startRadius: size * 0.6, endRadius: size * reach))
            .opacity(ghost)
            Keycap(size: size, awake: awake ? 1 : 0)
            if !awake {
                Text("z").font(Brand.type(size * 0.20, 800)).offset(x: size * 0.60, y: -size * 0.42)
                Text("z").font(Brand.type(size * 0.29, 800)).offset(x: size * 0.77, y: -size * 0.64)
            }
        }
        .foregroundStyle(Brand.ink)
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}

struct IconView: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 185, style: .continuous).fill(Brand.sponge)
            .frame(width: 824, height: 824)
            .overlay { KeyField(size: 450, ghost: 0.5, reach: 2.2).offset(x: -40, y: 50) }
            .clipShape(RoundedRectangle(cornerRadius: 185, style: .continuous))
            .frame(width: 1024, height: 1024)
    }
}
