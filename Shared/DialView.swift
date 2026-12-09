import HandfulClockCore
import SwiftUI

/// 文字盤の絵。アプリとウィジェットで共用する。
struct DialView: View {
    enum Style {
        /// アプリ: 数字・ロゴ・パワーリザーブ・秒針まで全部
        case full
        /// ホーム画面ウィジェット: 秒針なし(1分ごとにしか更新されないため)
        case widget
        /// ロック画面: 単色で、目盛りと針だけ
        case glyph
    }

    var kind: MovementKind
    var hands: HandAngles
    /// 正しい時刻の針(答え合わせ)。nil なら描かない。
    var truth: HandAngles?
    /// 機械式のゼンマイ残量(パワーリザーブ表示用)。
    var mainspring: Double?
    var style: Style = .full

    var body: some View {
        Canvas { ctx, size in
            let r = min(size.width, size.height) / 2
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            if style == .glyph {
                drawGlyph(&ctx, c, r)
            } else {
                drawFull(&ctx, c, r)
            }
        }
    }

    // MARK: カラー(ホーム画面・アプリ)

    private func drawFull(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat) {
        let showSeconds = style == .full
        // ケース(真鍮)とベゼル
        ctx.fill(Path(ellipseIn: circle(c, r)), with: .linearGradient(
            Gradient(colors: [Color(hex: 0xE2C58F), Color(hex: 0x9A7440), Color(hex: 0xC9A66B)]),
            startPoint: CGPoint(x: c.x - r, y: c.y - r), endPoint: CGPoint(x: c.x + r, y: c.y + r)))
        let dialR = r * 0.89
        ctx.fill(Path(ellipseIn: circle(c, r * 0.925)), with: .color(Color(hex: 0x6E5430)))
        // 白いエナメル文字盤
        ctx.fill(Path(ellipseIn: circle(c, dialR)), with: .radialGradient(
            Gradient(colors: [Color(hex: 0xFBFAF6), Color(hex: 0xEDE9DF)]),
            center: CGPoint(x: c.x - r * 0.2, y: c.y - r * 0.3), startRadius: 0, endRadius: dialR * 1.2))

        // 分目盛り
        for i in 0..<60 {
            let major = i % 5 == 0
            if !major && style == .widget && r < 60 { continue }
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
        if style == .full {
            ctx.draw(Text("HANDFUL").font(.system(size: r * 0.075, weight: .semibold)).kerning(r * 0.012)
                .foregroundColor(Color(hex: 0x18191B)), at: CGPoint(x: c.x, y: c.y + r * 0.3))
            ctx.draw(Text(kind.dialCaption).font(.system(size: r * 0.045))
                .foregroundColor(Color(hex: 0x5D5A54)), at: CGPoint(x: c.x, y: c.y + r * 0.4))
        }

        // パワーリザーブ表示(機械式のみ)
        if let level = mainspring {
            drawPowerReserve(&ctx, center: CGPoint(x: c.x, y: c.y - r * 0.2), radius: r * 0.2, level: level,
                             label: style == .full)
        }

        // 正しい時刻の針(答え合わせ)
        if let truth {
            let blue = Color(hex: 0x2A63C9).opacity(0.55)
            drawHand(&ctx, c, truth.hour, dialR * 0.5, r * 0.025, blue)
            drawHand(&ctx, c, truth.minute, dialR * 0.8, r * 0.018, blue)
            if showSeconds { drawHand(&ctx, c, truth.second, dialR * 0.86, r * 0.008, blue) }
        }

        // この時計の針
        let ink = Color(hex: 0x18191B)
        drawHand(&ctx, c, hands.hour, dialR * 0.5, r * 0.055, ink, tail: dialR * 0.08)
        drawHand(&ctx, c, hands.minute, dialR * 0.8, r * 0.038, ink, tail: dialR * 0.1)
        let red = Color(hex: 0xD23A22)
        if showSeconds {
            drawHand(&ctx, c, hands.second, dialR * 0.86, r * 0.012, red, tail: dialR * 0.2)
            ctx.fill(Path(ellipseIn: circle(c, r * 0.035)), with: .color(red))
        } else {
            ctx.fill(Path(ellipseIn: circle(c, r * 0.04)), with: .color(ink))
        }
        ctx.fill(Path(ellipseIn: circle(c, r * 0.012)), with: .color(Color(hex: 0xE2C58F)))
    }

    private func drawPowerReserve(_ ctx: inout GraphicsContext, center: CGPoint, radius: CGFloat, level: Double,
                                  label: Bool) {
        var arc = Path()
        arc.addArc(center: center, radius: radius, startAngle: .degrees(-150), endAngle: .degrees(-30), clockwise: false)
        ctx.stroke(arc, with: .color(.black.opacity(0.15)), style: StrokeStyle(lineWidth: radius * 0.18, lineCap: .round))
        var fill = Path()
        fill.addArc(center: center, radius: radius, startAngle: .degrees(-150),
                    endAngle: .degrees(-150 + 120 * min(1, max(0, level))), clockwise: false)
        let color = level < Calibration.lowPowerThreshold ? Color(hex: 0xD23A22) : Color(hex: 0x9A7440)
        ctx.stroke(fill, with: .color(color), style: StrokeStyle(lineWidth: radius * 0.18, lineCap: .round))
        if label {
            ctx.draw(Text("POWER RESERVE").font(.system(size: radius * 0.2)).foregroundColor(Color(hex: 0x5D5A54)),
                     at: CGPoint(x: center.x, y: center.y - radius * 0.25))
        }
    }

    // MARK: 単色(ロック画面)

    private func drawGlyph(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat) {
        ctx.stroke(Path(ellipseIn: circle(c, r * 0.96)), with: .color(.primary.opacity(0.5)), lineWidth: r * 0.06)
        for i in 0..<12 {
            var p = Path()
            p.move(to: point(c, Double(i) * 30, r * 0.82))
            p.addLine(to: point(c, Double(i) * 30, r * (i % 3 == 0 ? 0.64 : 0.72)))
            ctx.stroke(p, with: .color(.primary), style: StrokeStyle(lineWidth: r * (i % 3 == 0 ? 0.08 : 0.05), lineCap: .round))
        }
        if let level = mainspring {
            // 外周の弧でゼンマイ残量
            var arc = Path()
            arc.addArc(center: c, radius: r * 0.96, startAngle: .degrees(-90),
                       endAngle: .degrees(-90 + 360 * min(1, max(0, level))), clockwise: false)
            ctx.stroke(arc, with: .color(.primary), style: StrokeStyle(lineWidth: r * 0.08, lineCap: .round))
        }
        if let truth {
            drawHand(&ctx, c, truth.hour, r * 0.45, r * 0.05, .primary.opacity(0.35))
            drawHand(&ctx, c, truth.minute, r * 0.7, r * 0.04, .primary.opacity(0.35))
        }
        drawHand(&ctx, c, hands.hour, r * 0.45, r * 0.11, .primary)
        drawHand(&ctx, c, hands.minute, r * 0.7, r * 0.08, .primary)
        ctx.fill(Path(ellipseIn: circle(c, r * 0.09)), with: .color(.primary))
    }

    // MARK: 部品

    private func drawHand(_ ctx: inout GraphicsContext, _ c: CGPoint, _ angle: Double, _ length: CGFloat,
                          _ width: CGFloat, _ color: Color, tail: CGFloat = 0) {
        var p = Path()
        p.move(to: point(c, angle + 180, tail))
        p.addLine(to: point(c, angle, length))
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func circle(_ c: CGPoint, _ r: CGFloat) -> CGRect {
        CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
    }

    private func point(_ c: CGPoint, _ degrees: Double, _ length: CGFloat) -> CGPoint {
        let a = CGFloat(degrees * .pi / 180)
        return CGPoint(x: c.x + sin(a) * length, y: c.y - cos(a) * length)
    }
}

extension HandAngles {
    /// 正しい時刻の針の角度。
    static func trueTime(at t: Double, timeZone: TimeZone = .current) -> HandAngles {
        let offset = Double(timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: t)))
        var local = (t + offset).truncatingRemainder(dividingBy: 43_200)
        if local < 0 { local += 43_200 }
        return HandAngles(hour: local / 120, minute: local.truncatingRemainder(dividingBy: 3_600) / 10,
                          second: local.truncatingRemainder(dividingBy: 60) * 6)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
