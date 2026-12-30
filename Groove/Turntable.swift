import SwiftUI
import Combine

struct Turntable: View {
    let theme: DeckTheme
    let moving: Bool
    let hasTrack: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle = 0.0
    @State private var lastTick = Date()
    private let clock = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { geo in
            let side = max(1, min(geo.size.width, geo.size.height))
            let boardWidth = side * 0.99
            let boardHeight = side * 0.94
            let diameter = boardHeight * 0.84
            ZStack {
                RoundedRectangle(cornerRadius: side * 0.047)
                    .fill(.black.opacity(0.58))
                    .frame(width: boardWidth, height: boardHeight)
                    .offset(y: side * 0.016)
                    .blur(radius: 17)
                RoundedRectangle(cornerRadius: side * 0.047)
                    .fill(LinearGradient(colors: [theme.plate.opacity(0.95), theme.plate, theme.background], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay {
                        RoundedRectangle(cornerRadius: side * 0.047)
                            .strokeBorder(LinearGradient(colors: [.white.opacity(0.23), .black.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
                    }
                    .frame(width: boardWidth, height: boardHeight)
                Circle().fill(.black.opacity(0.75)).frame(width: diameter * 1.035, height: diameter * 1.035)
                    .offset(x: -side * 0.052, y: -side * 0.006)
                    .shadow(color: .black.opacity(0.65), radius: 6, x: 2, y: 4)
                RecordFace(accent: theme.accent)
                    .rotationEffect(.degrees(angle))
                    .frame(width: diameter, height: diameter)
                    .offset(x: -side * 0.052, y: -side * 0.006)
                    .accessibilityHidden(true)
                Circle().fill(LinearGradient(colors: [.white, .gray, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: diameter * 0.026, height: diameter * 0.026)
                    .offset(x: -side * 0.052, y: -side * 0.006)
                Tonearm(engaged: hasTrack, accent: theme.accent)
                    .frame(width: boardWidth, height: boardHeight)
                    .allowsHitTesting(false)
                HStack(spacing: 6) {
                    Circle().fill(moving ? theme.accent : .gray.opacity(0.6)).frame(width: side * 0.012, height: side * 0.012)
                    Text("33").font(.system(size: max(8, side * 0.019), weight: .semibold, design: .monospaced))
                }.foregroundStyle(.white.opacity(0.6))
                    .position(x: geo.size.width / 2 + boardWidth * 0.39, y: geo.size.height / 2 + boardHeight * 0.40)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onReceive(clock) { now in
            let elapsed = min(0.15, max(0, now.timeIntervalSince(lastTick)))
            lastTick = now
            // Decorative platter motion; no audio, beat or waveform processing.
            if moving && !reduceMotion { angle = (angle + elapsed * 200).truncatingRemainder(dividingBy: 360) }
        }
        .accessibilityLabel("Decorative record turntable")
    }
}

private struct RecordFace: View {
    let accent: Color
    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(Color(red: 0.055, green: 0.058, blue: 0.066))
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let r = min(size.width, size.height) / 2
                    for i in 0..<94 {
                        let ratio = 0.365 + CGFloat(i) * 0.0066
                        let radius = r * ratio
                        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                        let brightness = i % 11 == 0 ? 0.20 : (i % 3 == 0 ? 0.095 : 0.035)
                        context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(brightness)), lineWidth: i % 11 == 0 ? 0.85 : 0.55)
                    }
                }
                Circle().fill(AngularGradient(colors: [.clear, .white.opacity(0.13), .clear, .black.opacity(0.4), .clear, .white.opacity(0.075), .clear], center: .center))
                Circle().strokeBorder(.white.opacity(0.12), lineWidth: 1)
                Circle().fill(.black.opacity(0.7)).frame(width: d * 0.335, height: d * 0.335)
                Circle().fill(LinearGradient(colors: [accent, accent.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: d * 0.31, height: d * 0.31)
                Circle().strokeBorder(.black.opacity(0.23), lineWidth: 1).frame(width: d * 0.27, height: d * 0.27)
                VStack(spacing: d * 0.017) {
                    Text("G").font(.system(size: d * 0.09, weight: .heavy, design: .serif))
                    Rectangle().fill(.black.opacity(0.5)).frame(width: d * 0.12, height: 0.8)
                    Text("SIDE A").font(.system(size: max(6, d * 0.016), weight: .bold, design: .monospaced)).tracking(1)
                }.foregroundStyle(.black.opacity(0.72)).offset(y: -d * 0.019)
            }
        }
    }
}

private struct Tonearm: View {
    let engaged: Bool
    let accent: Color
    var body: some View {
        Canvas { context, size in
            let p = CGPoint(x: size.width * 0.872, y: size.height * 0.165)
            let r = size.height * 0.047
            let base = CGRect(x: p.x-r, y: p.y-r, width: r*2, height: r*2)
            context.fill(Path(ellipseIn: base.insetBy(dx: -3, dy: -3)), with: .color(.black.opacity(0.65)))
            context.fill(Path(ellipseIn: base), with: .linearGradient(Gradient(colors: [.gray, Color(white: 0.25), Color(white: 0.65)]), startPoint: CGPoint(x: p.x-r, y: p.y-r), endPoint: CGPoint(x: p.x+r, y: p.y+r)))
            let end = engaged ? CGPoint(x: size.width * 0.63, y: size.height * 0.70) : CGPoint(x: size.width * 0.886, y: size.height * 0.77)
            let elbow = engaged ? CGPoint(x: size.width * 0.78, y: size.height * 0.60) : CGPoint(x: size.width * 0.88, y: size.height * 0.63)
            var arm = Path(); arm.move(to: p); arm.addLine(to: elbow); arm.addLine(to: end)
            context.stroke(arm, with: .color(.black.opacity(0.7)), style: StrokeStyle(lineWidth: size.height * 0.028, lineCap: .round, lineJoin: .round))
            context.stroke(arm, with: .linearGradient(Gradient(colors: [Color(white: 0.88), Color(white: 0.42), Color(white: 0.75)]), startPoint: CGPoint(x: p.x-r, y: p.y), endPoint: CGPoint(x: p.x+r, y: end.y)), style: StrokeStyle(lineWidth: size.height * 0.017, lineCap: .round, lineJoin: .round))
            let cap = CGRect(x: end.x-size.height*0.012, y: end.y-size.height*0.023, width: size.height*0.025, height: size.height*0.045)
            context.fill(Path(roundedRect: cap, cornerRadius: 2), with: .color(.black.opacity(0.94)))
            context.fill(Path(ellipseIn: CGRect(x: p.x-r*0.39, y: p.y-r*0.39, width: r*0.78, height: r*0.78)), with: .color(accent.opacity(0.8)))
        }
        .accessibilityHidden(true)
    }
}
