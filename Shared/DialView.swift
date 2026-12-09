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

    // MARK: フラット(ホーム画面・アプリ)

    /// 線と面だけの2Dの時計。灰色のフレームと白い文字盤を黒い輪郭で縁取り、数字は置かない。
    private func drawFull(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat) {
        let showSeconds = style == .full
        let ink = DialPalette.ink
        let line = r * 0.022
        let caseR = r - line / 2
        let dialR = r * 0.86

        // フレーム(灰色に黒い輪郭)と文字盤(白に黒い輪郭)
        ctx.fill(Path(ellipseIn: circle(c, caseR)), with: .color(DialPalette.frame))
        ctx.stroke(Path(ellipseIn: circle(c, caseR)), with: .color(ink), lineWidth: line)
        ctx.fill(Path(ellipseIn: circle(c, dialR)), with: .color(DialPalette.dial))
        ctx.stroke(Path(ellipseIn: circle(c, dialR)), with: .color(ink), lineWidth: line)

        // 目盛り(数字なし)
        for i in 0..<60 {
            let hourMark = i % 5 == 0
            if !hourMark && style == .widget && r < 60 { continue }
            let quarter = i % 15 == 0
            let a = Double(i) * 6
            var p = Path()
            p.move(to: point(c, a, dialR * 0.93))
            p.addLine(to: point(c, a, dialR * (quarter ? 0.74 : hourMark ? 0.8 : 0.88)))
            ctx.stroke(p, with: .color(ink),
                       style: StrokeStyle(lineWidth: hourMark ? r * (quarter ? 0.04 : 0.028) : r * 0.01, lineCap: .butt))
        }

        // ロゴと型式
        if style == .full {
            ctx.draw(Text("HANDFUL").font(.system(size: r * 0.07, weight: .semibold)).kerning(r * 0.012)
                .foregroundColor(ink), at: CGPoint(x: c.x, y: c.y + r * 0.32))
            ctx.draw(Text(kind.dialCaption).font(.system(size: r * 0.042))
                .foregroundColor(ink.opacity(0.6)), at: CGPoint(x: c.x, y: c.y + r * 0.42))
        }

        // パワーリザーブ表示(機械式のみ)
        if let level = mainspring {
            drawPowerReserve(&ctx, center: CGPoint(x: c.x, y: c.y - r * 0.2), radius: r * 0.2, level: level,
                             label: style == .full)
        }

        // 正しい時刻の針(答え合わせ)
        if let truth {
            let blue = DialPalette.truth
            drawHand(&ctx, c, truth.hour, dialR * 0.5, r * 0.025, blue)
            drawHand(&ctx, c, truth.minute, dialR * 0.8, r * 0.018, blue)
            if showSeconds { drawHand(&ctx, c, truth.second, dialR * 0.86, r * 0.008, blue) }
        }

        // この時計の針(平らな黒、秒針だけ赤)
        drawHand(&ctx, c, hands.hour, dialR * 0.5, r * 0.06, ink, tail: dialR * 0.1, lineCap: .butt)
        drawHand(&ctx, c, hands.minute, dialR * 0.82, r * 0.04, ink, tail: dialR * 0.12, lineCap: .butt)
        if showSeconds {
            let red = DialPalette.second
            drawHand(&ctx, c, hands.second, dialR * 0.88, r * 0.012, red, tail: dialR * 0.22, lineCap: .butt)
            ctx.fill(Path(ellipseIn: circle(point(c, hands.second + 180, dialR * 0.16), r * 0.035)), with: .color(red))
            ctx.fill(Path(ellipseIn: circle(c, r * 0.04)), with: .color(red))
        } else {
            ctx.fill(Path(ellipseIn: circle(c, r * 0.045)), with: .color(ink))
        }
        ctx.fill(Path(ellipseIn: circle(c, r * 0.014)), with: .color(DialPalette.dial))
    }

    private func drawPowerReserve(_ ctx: inout GraphicsContext, center: CGPoint, radius: CGFloat, level: Double,
                                  label: Bool) {
        let ink = DialPalette.ink
        let width = radius * 0.14
        var arc = Path()
        arc.addArc(center: center, radius: radius, startAngle: .degrees(-150), endAngle: .degrees(-30), clockwise: false)
        ctx.stroke(arc, with: .color(ink.opacity(0.15)), style: StrokeStyle(lineWidth: width, lineCap: .butt))
        var fill = Path()
        fill.addArc(center: center, radius: radius, startAngle: .degrees(-150),
                    endAngle: .degrees(-150 + 120 * min(1, max(0, level))), clockwise: false)
        let color = level < Calibration.lowPowerThreshold ? DialPalette.second : ink
        ctx.stroke(fill, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .butt))
        // 両端の目盛り
        for a in [-150.0, -30.0] {
            var p = Path()
            let rad = CGFloat(a * .pi / 180)
            p.move(to: CGPoint(x: center.x + cos(rad) * radius * 0.82, y: center.y + sin(rad) * radius * 0.82))
            p.addLine(to: CGPoint(x: center.x + cos(rad) * radius * 1.18, y: center.y + sin(rad) * radius * 1.18))
            ctx.stroke(p, with: .color(ink), lineWidth: radius * 0.05)
        }
        if label {
            ctx.draw(Text("POWER RESERVE").font(.system(size: radius * 0.2)).foregroundColor(ink.opacity(0.6)),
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
                          _ width: CGFloat, _ color: Color, tail: CGFloat = 0, lineCap: CGLineCap = .round) {
        var p = Path()
        p.move(to: point(c, angle + 180, tail))
        p.addLine(to: point(c, angle, length))
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: lineCap))
    }

    private func circle(_ c: CGPoint, _ r: CGFloat) -> CGRect {
        CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
    }

    private func point(_ c: CGPoint, _ degrees: Double, _ length: CGFloat) -> CGPoint {
        let a = CGFloat(degrees * .pi / 180)
        return CGPoint(x: c.x + sin(a) * length, y: c.y - cos(a) * length)
    }
}

/// 2Dデザインの色。フレームを白にしたいときは frame を .white にする。
enum DialPalette {
    static let frame = Color(hex: 0xD9D9D6)
    static let dial = Color.white
    static let ink = Color(hex: 0x111111)
    static let second = Color(hex: 0xD23A22)
    static let truth = Color(hex: 0x2A63C9).opacity(0.55)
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
