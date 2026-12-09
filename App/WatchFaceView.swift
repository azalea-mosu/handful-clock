import HandfulClockCore
import SwiftUI

/// 文字盤と竜頭。竜頭は タップで引く/押す、上下ドラッグで巻く(引いた状態なら針を回す)。
/// 竜頭を引いている間は、文字盤をなぞって分針を回すこともできる。
struct WatchFaceView: View {
    @Environment(ClockStore.self) private var store
    @State private var crownDrag: CGFloat = 0
    @State private var dialAngle: Double?

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width - 28, geo.size.height)
            let watch = store.watch
            HStack(spacing: 0) {
                dial(watch: watch, side: side)
                    .frame(width: side, height: side)
                crown(pulled: watch.crownPulled, side: side)
                    .offset(x: -side * 0.012)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1.07, contentMode: .fit)
    }

    // MARK: 文字盤

    private func dial(watch: Watch, side: CGFloat) -> some View {
        let hands = watch.handAngles()
        let truth = trueAngles(store.now)
        let reveal = store.reveal
        return Canvas { ctx, size in
            let r = size.width / 2
            let c = CGPoint(x: r, y: r)

            // ケース(真鍮)とベゼル
            let caseRect = CGRect(origin: .zero, size: size)
            ctx.fill(Path(ellipseIn: caseRect), with: .linearGradient(
                Gradient(colors: [Color(hex: 0xE2C58F), Color(hex: 0x9A7440), Color(hex: 0xC9A66B)]),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            let dialR = r * 0.89
            ctx.fill(Path(ellipseIn: circle(c, r * 0.925)), with: .color(Color(hex: 0x6E5430)))
            // 白いエナメル文字盤
            ctx.fill(Path(ellipseIn: circle(c, dialR)), with: .radialGradient(
                Gradient(colors: [Color(hex: 0xFBFAF6), Color(hex: 0xEDE9DF)]),
                center: CGPoint(x: r * 0.8, y: r * 0.7), startRadius: 0, endRadius: dialR * 1.2))

            // 分目盛り
            for i in 0..<60 {
                let major = i % 5 == 0
                let a = Double(i) * 6
                var p = Path()
                p.move(to: point(c, a, dialR * 0.95))
                p.addLine(to: point(c, a, dialR * (major ? 0.84 : 0.9)))
                ctx.stroke(p, with: .color(.black.opacity(major ? 0.9 : 0.55)),
                           style: StrokeStyle(lineWidth: major ? r * 0.022 : r * 0.008, lineCap: .butt))
            }
            // 数字
            for n in 1...12 {
                let text = Text("\(n)").font(.system(size: r * 0.12, weight: .medium, design: .rounded))
                    .foregroundColor(Color(hex: 0x18191B))
                ctx.draw(text, at: point(c, Double(n) * 30, dialR * 0.7))
            }

            // ロゴと型式
            ctx.draw(Text("HANDFUL").font(.system(size: r * 0.075, weight: .semibold)).kerning(r * 0.012)
                .foregroundColor(Color(hex: 0x18191B)), at: CGPoint(x: r, y: r * 1.3))
            ctx.draw(Text(watch.kind.dialCaption).font(.system(size: r * 0.045))
                .foregroundColor(Color(hex: 0x5D5A54)), at: CGPoint(x: r, y: r * 1.4))

            // パワーリザーブ表示(機械式のみ)
            if watch.kind.isMechanical {
                drawPowerReserve(&ctx, center: CGPoint(x: r, y: r * 0.62), radius: r * 0.2, level: watch.mainspring)
            }

            // 正しい時刻の針(答え合わせ)
            if reveal {
                let blue = Color(hex: 0x2A63C9).opacity(0.55)
                drawHand(&ctx, c, truth.hour, dialR * 0.5, r * 0.025, blue)
                drawHand(&ctx, c, truth.minute, dialR * 0.8, r * 0.018, blue)
                drawHand(&ctx, c, truth.second, dialR * 0.86, r * 0.008, blue)
            }

            // この時計の針
            let ink = Color(hex: 0x18191B)
            drawHand(&ctx, c, hands.hour, dialR * 0.5, r * 0.055, ink, tail: dialR * 0.08)
            drawHand(&ctx, c, hands.minute, dialR * 0.8, r * 0.038, ink, tail: dialR * 0.1)
            let red = Color(hex: 0xD23A22)
            drawHand(&ctx, c, hands.second, dialR * 0.86, r * 0.012, red, tail: dialR * 0.2)
            ctx.fill(Path(ellipseIn: circle(c, r * 0.035)), with: .color(red))
            ctx.fill(Path(ellipseIn: circle(c, r * 0.012)), with: .color(Color(hex: 0xE2C58F)))
        }
        .contentShape(Circle())
        .gesture(dialGesture(side: side), including: watch.crownPulled ? .all : .none)
        .accessibilityElement()
        .accessibilityLabel("この時計は \(Fmt.time(watch.displayedTime))")
        .accessibilityValue(store.reveal ? Fmt.deviation(watch.deviation(at: store.now)) : "")
    }

    private func drawPowerReserve(_ ctx: inout GraphicsContext, center: CGPoint, radius: CGFloat, level: Double) {
        var arc = Path()
        arc.addArc(center: center, radius: radius, startAngle: .degrees(-150), endAngle: .degrees(-30), clockwise: false)
        ctx.stroke(arc, with: .color(.black.opacity(0.15)), style: StrokeStyle(lineWidth: radius * 0.18, lineCap: .round))
        var fill = Path()
        fill.addArc(center: center, radius: radius, startAngle: .degrees(-150),
                    endAngle: .degrees(-150 + 120 * level), clockwise: false)
        let color = level < Calibration.lowPowerThreshold ? Color(hex: 0xD23A22) : Color(hex: 0x9A7440)
        ctx.stroke(fill, with: .color(color), style: StrokeStyle(lineWidth: radius * 0.18, lineCap: .round))
        ctx.draw(Text("POWER RESERVE").font(.system(size: radius * 0.2)).foregroundColor(Color(hex: 0x5D5A54)),
                 at: CGPoint(x: center.x, y: center.y - radius * 0.25))
    }

    private func drawHand(_ ctx: inout GraphicsContext, _ c: CGPoint, _ angle: Double, _ length: CGFloat,
                          _ width: CGFloat, _ color: Color, tail: CGFloat = 0) {
        var p = Path()
        p.move(to: point(c, angle + 180, tail))
        p.addLine(to: point(c, angle, length))
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func trueAngles(_ t: Double) -> HandAngles {
        let offset = Double(TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: t)))
        let local = (t + offset).truncatingRemainder(dividingBy: 43_200)
        return HandAngles(hour: local / 120, minute: local.truncatingRemainder(dividingBy: 3_600) / 10,
                          second: local.truncatingRemainder(dividingBy: 60) * 6)
    }

    /// 竜頭を引いている間、文字盤をなぞると分針が回る(1周 = 1時間)。
    private func dialGesture(side: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                let dx = v.location.x - side / 2, dy = v.location.y - side / 2
                let a = atan2(dx, -dy) * 180 / .pi
                if let prev = dialAngle {
                    var d = a - prev
                    if d > 180 { d -= 360 }
                    if d < -180 { d += 360 }
                    let before = (store.watch.displayedTime / 60).rounded(.down)
                    store.turnHands(by: d / 360 * 3_600)
                    if (store.watch.displayedTime / 60).rounded(.down) != before { Haptics.handDetent() }
                }
                dialAngle = a
            }
            .onEnded { _ in dialAngle = nil }
    }

    // MARK: 竜頭

    private func crown(pulled: Bool, side: CGFloat) -> some View {
        let w = side * 0.07, h = side * 0.16
        return ZStack {
            RoundedRectangle(cornerRadius: w * 0.3)
                .fill(LinearGradient(colors: [Color(hex: 0xE2C58F), Color(hex: 0x8A6634), Color(hex: 0xD9BB82)],
                                     startPoint: .top, endPoint: .bottom))
            // ギザギザ(ローレット)。巻くとドラッグ量に合わせて流れる。
            VStack(spacing: h * 0.06) {
                ForEach(0..<9, id: \.self) { _ in
                    Rectangle().fill(.black.opacity(0.25)).frame(height: h * 0.03)
                }
            }
            .offset(y: crownDrag.truncatingRemainder(dividingBy: h * 0.09))
            .clipped()
            .padding(.vertical, h * 0.06)
        }
        .frame(width: w, height: h)
        .offset(x: pulled ? w * 0.6 : 0)
        .animation(.spring(duration: 0.25), value: pulled)
        .contentShape(Rectangle().inset(by: -16))
        .gesture(crownGesture(pulled: pulled))
        .simultaneousGesture(TapGesture().onEnded { store.toggleCrown() })
        .accessibilityElement()
        .accessibilityLabel(pulled ? "竜頭(引き出し中)" : "竜頭")
        .accessibilityHint("ダブルタップで引く・押し込む。上下スワイプで巻く・針を回す")
        .accessibilityAdjustableAction { dir in
            let sign: Double = dir == .increment ? 1 : -1
            if store.watch.crownPulled { store.turnHands(by: 60 * sign) } else if sign > 0 { store.windCrown() }
        }
    }

    /// 上下ドラッグ: 押し込んだ状態ならゼンマイを巻く(上方向のみ)、引いた状態なら針を回す。
    private func crownGesture(pulled: Bool) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { v in
                let detent: CGFloat = 9
                let delta = -v.translation.height - crownDrag
                guard abs(delta) >= detent else { return }
                let clicks = Int(delta / detent)
                crownDrag += CGFloat(clicks) * detent
                if store.watch.crownPulled {
                    store.turnHands(by: Double(clicks) * 60)
                    Haptics.handDetent()
                } else if clicks > 0 {
                    for _ in 0..<clicks { store.windCrown() }
                }
            }
            .onEnded { _ in crownDrag = 0 }
    }

    private func circle(_ c: CGPoint, _ r: CGFloat) -> CGRect {
        CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
    }

    private func point(_ c: CGPoint, _ degrees: Double, _ length: CGFloat) -> CGPoint {
        let a = CGFloat(degrees * .pi / 180)
        return CGPoint(x: c.x + sin(a) * length, y: c.y - cos(a) * length)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
