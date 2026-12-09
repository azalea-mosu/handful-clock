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
    /// 機械式のゼンマイ残量(ロック画面の外周の弧で表示)。
    var mainspring: Double?
    var style: Style = .full

    @Environment(\.colorScheme) private var colorScheme
    private var palette: DialPalette { DialPalette(colorScheme) }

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

    // MARK: シンプル + ガラス(ホーム画面・アプリ)

    /// 白い文字盤に12本の目盛りと黒い針だけ。上にガラスの反射と縁を重ねる。
    private func drawFull(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat) {
        let showSeconds = style == .full
        let ink = palette.ink
        let glassR = r * 0.97
        let R = r * 0.86 // 目盛りの外端

        // 文字盤
        ctx.fill(Path(ellipseIn: circle(c, glassR)), with: .color(palette.dial))

        // 目盛り: 3・6・9・12時は太く短い棒、ほかは細い線
        for i in 0..<12 {
            let a = Double(i) * 30
            let quarter = i % 3 == 0
            var p = Path()
            p.move(to: point(c, a, R * (quarter ? 0.84 : 0.87)))
            p.addLine(to: point(c, a, R * (quarter ? 1.0 : 0.985)))
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: R * (quarter ? 0.055 : 0.02), lineCap: .butt))
        }

        // 正しい時刻の針(答え合わせ)
        if let truth {
            let blue = palette.truth
            drawHand(&ctx, c, truth.hour, R * 0.53, R * 0.03, blue)
            drawHand(&ctx, c, truth.minute, R * 0.76, R * 0.022, blue)
            if showSeconds { drawHand(&ctx, c, truth.second, R * 0.6, R * 0.01, blue) }
        }

        // この時計の針
        drawHand(&ctx, c, hands.hour, R * 0.53, R * 0.05, ink, tail: R * 0.24)
        drawHand(&ctx, c, hands.minute, R * 0.76, R * 0.045, ink, tail: R * 0.24)
        if showSeconds {
            drawHand(&ctx, c, hands.second, R * 0.6, R * 0.015, palette.second, tail: R * 0.23)
        }
        ctx.fill(Path(ellipseIn: circle(c, R * 0.11)), with: .color(ink))

        drawGlass(&ctx, c, glassR)
    }

    /// ガラスの質感: 左上の反射、斜めの光の帯、縁のわずかな陰り。縁そのものは輪郭線だけ。
    private func drawGlass(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat) {
        let disc = Path(ellipseIn: circle(c, r))
        // 左上の三日月形の反射(大きな円から、右下にずらした円を引く)
        var crescent = Path(ellipseIn: circle(c, r * 0.94))
        crescent = crescent.subtracting(Path(ellipseIn: circle(CGPoint(x: c.x + r * 0.22, y: c.y + r * 0.3), r * 1.02)))
        ctx.fill(crescent, with: .linearGradient(
            Gradient(stops: [.init(color: palette.sheen.opacity(0.10), location: 0),
                             .init(color: palette.sheen.opacity(0.0), location: 1)]),
            startPoint: CGPoint(x: c.x - r, y: c.y - r), endPoint: CGPoint(x: c.x, y: c.y)))
        // 斜めに走る細い光の帯
        ctx.drawLayer { layer in
            layer.clip(to: disc)
            var band = Path()
            band.move(to: CGPoint(x: c.x - r * 0.9, y: c.y - r * 0.15))
            band.addLine(to: CGPoint(x: c.x - r * 0.15, y: c.y - r * 0.9))
            band.addLine(to: CGPoint(x: c.x + r * 0.02, y: c.y - r * 0.9))
            band.addLine(to: CGPoint(x: c.x - r * 0.9, y: c.y + r * 0.02))
            band.closeSubpath()
            layer.fill(band, with: .linearGradient(
                Gradient(colors: [palette.sheen.opacity(0), palette.sheen.opacity(0.07), palette.sheen.opacity(0)]),
                startPoint: CGPoint(x: c.x - r * 0.9, y: c.y - r * 0.9), endPoint: CGPoint(x: c.x - r * 0.4, y: c.y - r * 0.4)))
            // 下側の陰り(ガラスの厚み)
            layer.fill(disc, with: .radialGradient(
                Gradient(stops: [.init(color: .clear, location: 0.82), .init(color: palette.shade.opacity(0.06), location: 1)]),
                center: CGPoint(x: c.x, y: c.y - r * 0.06), startRadius: 0, endRadius: r * 1.04))
        }
        // 縁は輪郭線だけ
        ctx.stroke(disc, with: .color(palette.ink), lineWidth: r * 0.018)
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

/// 文字盤の色。ライトモードは白地に黒い線、ダークモードは黒地に白い線。
/// 秒針を赤にしたいときは second を Color(hex: 0xD23A22) にする。
struct DialPalette {
    let dial: Color
    let ink: Color
    let second: Color
    let truth: Color
    /// ガラスの反射や陰りに使う色(地の色と反対側)
    let sheen: Color
    let shade: Color

    init(_ scheme: ColorScheme) {
        let dark = scheme == .dark
        dial = dark ? .black : .white
        ink = dark ? .white : Color(hex: 0x111111)
        second = ink
        truth = dark ? Color(hex: 0x6C9CFF).opacity(0.7) : Color(hex: 0x2A63C9).opacity(0.55)
        sheen = dark ? .white : Color(white: 0.55)
        shade = dark ? .white : .black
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
