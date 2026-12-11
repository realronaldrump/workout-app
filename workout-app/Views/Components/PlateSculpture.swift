import SwiftUI

/// The rim fills clockwise toward the weekly goal. Numbers and VoiceOver live
/// in the parent, so the illustration can be omitted at very large text sizes.
struct PlateSculpture: View {
    let progress: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        let value = progress.isFinite ? min(max(progress, 0), 1) : 0
        let ready = appeared || reduceMotion
        ZStack {
            // The machined face never redraws during the rim animation.
            Canvas { context, size in
                PlateDrawing.draw(in: &context, size: size)
            }

            Circle()
                .trim(from: 0, to: ready ? value : 0)
                .stroke(
                    LinearGradient(colors: [.white, Color(red: 0.47, green: 0.96, blue: 1)],
                                   startPoint: .top, endPoint: .bottom),
                    style: StrokeStyle(lineWidth: 5, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: 167, height: 167)
                .scaleEffect(x: PlateDrawing.foreshortening, y: 1)
                .offset(x: -10)
                .rotationEffect(.degrees(PlateDrawing.tilt))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.65), value: ready)
                .animation(reduceMotion ? nil : Theme.Animation.smooth, value: value)
        }
        .frame(width: 200, height: 200)
        .rotationEffect(.degrees(ready ? 0 : -12))
        .animation(reduceMotion ? nil : .smooth(duration: 0.55), value: ready)
        .onAppear { appeared = true }
        .visualScaleToFit(side: 200)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private extension View {
    /// Scale both the strokes and their coordinates from the same drawing space.
    func visualScaleToFit(side: CGFloat) -> some View {
        GeometryReader { proxy in
            let fit = min(proxy.size.width, proxy.size.height) / side
            self.scaleEffect(fit)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
    }
}

private enum PlateDrawing {
    static let tilt = 17.0
    static let foreshortening: CGFloat = 0.84

    static func draw(in context: inout GraphicsContext, size: CGSize) {
        context.translateBy(x: size.width / 2, y: size.height / 2)
        context.rotate(by: .degrees(tilt))
        // Project the cylindrical side wall, then the rubber face and steel hub.
        let edge = CGRect(x: -90 * foreshortening - 10, y: -90, width: 180 * foreshortening + 20, height: 180)
        let sleeve = Path(roundedRect: edge, cornerSize: CGSize(width: 90 * foreshortening, height: 90))
        context.fill(sleeve, with: shade([0x659BFF, 0x183AAB, 0x0A2273, 0x1948C9, 0x061752, 0x020B2E], radius: 90, vertical: true))
        context.scaleBy(x: foreshortening, y: 1)
        context.translateBy(x: -10 / foreshortening, y: 0)
        for offset in [8.0, 14.0] {
            let seam = circle(89.4).offsetBy(dx: offset, dy: 0)
            context.stroke(seam, with: .color(.black.opacity(0.3)), lineWidth: 1.2)
            context.stroke(seam.offsetBy(dx: 1.1, dy: 0), with: .color(.white.opacity(0.16)), lineWidth: 0.7)
        }
        context.fill(circle(90), with: shade([0xB1D8FF, 0x447FFF, 0x1236A5, 0x081865], radius: 90))
        context.fill(circle(88), with: shade([0x5B99FF, 0x245FEF, 0x1132A4], radius: 88))
        context.stroke(circle(83.5), with: .color(rgb(0x0C216E).opacity(0.86)), lineWidth: 5.8)
        context.stroke(circle(80.3), with: .color(.white.opacity(0.24)), lineWidth: 0.8)
        context.fill(circle(76), with: shade([0x123896, 0x2051D5, 0x68A6FF], radius: 76))
        context.fill(circle(73.5), with: shade([0x3C81FF, 0x1949DC, 0x0C2FAD], radius: 74))

        for index in 0..<3 {
            var grip = context
            grip.rotate(by: .degrees(Double(index) * 120 - 17))
            drawGrip(in: &grip)
        }
        drawHub(in: &context)
    }

    private static func drawGrip(in context: inout GraphicsContext) {
        var slot = Path()
        slot.addArc(center: .zero, radius: 54, startAngle: .degrees(-121), endAngle: .degrees(-59), clockwise: false)
        func bevel(_ width: CGFloat) -> StrokeStyle {
            StrokeStyle(lineWidth: width, lineCap: .round)
        }
        context.stroke(slot, with: shade([0x06208C, 0x609CFF], radius: 62), style: bevel(28))
        context.stroke(slot, with: .color(rgb(0x102B8A)), style: bevel(24))
        context.stroke(slot, with: shade([0x05113F, 0x153FB7, 0x3568ED], radius: 65), style: bevel(21))
        // A second, displaced aperture reveals the inner wall of each handhold.
        var inside = context
        inside.clip(to: slot.strokedPath(bevel(21)))
        let shift = CGSize(width: 10, height: 2).applying(context.transform.inverted())
        inside.translateBy(x: shift.width, y: shift.height)
        inside.stroke(slot, with: .color(rgb(0x060F29)), style: bevel(21))

        var marker = context
        marker.rotate(by: .degrees(60))
        for index in -2...2 {
            var ridge = marker
            ridge.rotate(by: .degrees(Double(index) * 5))
            let tick = Path(roundedRect: CGRect(x: -0.9, y: -68, width: 1.8, height: index == 0 ? 11 : 7), cornerRadius: 0.9)
            ridge.fill(tick, with: .color(.white.opacity(0.35)))
        }
    }

    private static func drawHub(in context: inout GraphicsContext) {
        context.fill(circle(35), with: shade([0x629EFF, 0x1743C0, 0x031756], radius: 35))
        context.fill(circle(32), with: shade([0x0C2885, 0x356FFF], radius: 32))
        context.fill(circle(28.5), with: .color(rgb(0x091B51)))
        let steel: [UInt32] = [0x5A7195, 0xF5FBFF, 0x79879C, 0xDBEAFD, 0x4A5872, 0xFEFFFF, 0x637493, 0xF0FCFF, 0x5A7195]
        context.fill(circle(26.5), with: .conicGradient(Gradient(colors: steel.map(rgb)), center: .zero))
        context.stroke(circle(24.5), with: .color(.white.opacity(0.5)), lineWidth: 0.7)
        context.stroke(circle(17), with: .color(.black.opacity(0.35)), lineWidth: 0.8)
        context.fill(circle(15), with: shade([0xF7FAFF, 0x3F4E68], radius: 15))
        context.fill(circle(13), with: shade([0x121E35, 0x5F7296, 0x151F31], radius: 13, vertical: true))
        context.clip(to: circle(13))
        context.fill(circle(13).offsetBy(dx: 8, dy: 0), with: .color(rgb(0x050B1B)))
    }

    private static func circle(_ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius))
    }

    private static func shade(_ colors: [UInt32], radius: CGFloat, vertical: Bool = false) -> GraphicsContext.Shading {
        let width = vertical ? 0 : radius * 0.5
        return .linearGradient(Gradient(colors: colors.map(rgb)),
                               startPoint: CGPoint(x: -width, y: -radius), endPoint: CGPoint(x: width, y: radius))
    }

    nonisolated private static func rgb(_ value: UInt32) -> Color {
        Color(red: Double(value >> 16) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }
}
