import SwiftUI

struct HomeView: View {
    let trusted: Bool
    let error: String?
    var bounce = 0
    var onMascot: (CGRect) -> Void = { _ in }
    var onButton: (CGRect) -> Void = { _ in }
    let action: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            KeyField(size: 116, awake: true)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onMascot($0) }
                .phaseAnimator([1.0, 1.07, 1.0], trigger: bounce) { $0.scaleEffect($1) } animation: { _ in .easeOut(duration: 0.14) }
                .padding(.top, 84)
            Text("wipe").font(Brand.type(46, 900)).tracking(-1.4).padding(.top, 20)
            Text(trusted
                 ? "Puts your keys to sleep while you clean.\nPress ⌃ ⌥ ⌘ U to wake them."
                 : "To block keys, Wipe needs Accessibility access. Turn it on in System Settings, then come back.")
                .font(Brand.type(14, 500))
                .multilineTextAlignment(.center).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            if let error {
                Text(error).font(Brand.type(13, 700)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            }
            Button(action: action) {
                Text(trusted ? "Lock keyboard" : "Open System Settings")
                    .font(Brand.type(16, 700)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Brand.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.bottom, 6) // the space bar's front edge
                    .background(Brand.spongeSide, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(Press()).padding(.top, 24)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onButton($0) }
        }
        .foregroundStyle(Brand.ink)
        .padding(.horizontal, 32).padding(.bottom, 32)
        .frame(width: 330)
        .background(Brand.sponge)
        .clipped()
        .ignoresSafeArea()
    }
}

struct Press: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed ? 0.97 : 1).animation(.easeOut(duration: 0.12), value: c.isPressed)
    }
}
