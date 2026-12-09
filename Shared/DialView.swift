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
    /// 動かない部分(影・縁・目盛り)と針を別々に描くための指定。
    var layer: Layer = .all

    enum Layer { case all, face, hands }

    @Environment(\.colorScheme) private var colorScheme
    private var palette: DialPalette { DialPalette(colorScheme) }

    var body: some View {
        if style == .glyph {
            canvas
        } else if layer == .all {
            // 影のぼかしは重いので、動かない部分は一度だけ描き、毎フレーム描き直すのは針だけにする
            ZStack {
                StaticFace(style: style).equatable()
                DialView(kind: kind, hands: hands, truth: truth, mainspring: mainspring, style: style, layer: .hands)
            }
        } else {
            canvas
        }
    }

    private var canvas: some View {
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

    /// 文字盤の動かない部分。style が同じなら描き直さない(色の切り替えには追従する)。
    private struct StaticFace: View, Equatable {
        let style: Style
        var body: some View {
            DialView(kind: .handWound, hands: HandAngles(hour: 0, minute: 0, second: 0), style: style, layer: .face)
        }
    }

    // MARK: 中抜きの線 + ニューモーフィズム(ホーム画面・アプリ)

    /// 線はすべて二重の輪郭(中抜き)。縁はドーナツ型、時刻の位置は箱、針は細長いカプセル。
    /// 文字盤は地と同じ色で、すぐ外側の明暗の影で浮き出て見える(ニューモーフィズム)。
    private func drawFull(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat) {
        let showSeconds = style == .full
        let pal = palette
        let outerR = r * 0.8       // 影がはみ出す分の余白を残す
        let innerR = outerR * 0.9  // ドーナツの内側 = 文字の面
        let line = max(1, r * 0.011)

        // 浮き出し: 左上に明るい影、右下に暗い影。影は文字盤より下の層に描き、
        // 文字盤そのものは単色で一番上に重ねる(光と影が文字盤の上に入り込まないように)
        let face = GraphicsContext.Shading.color(pal.surface)
        if layer != .hands { drawFace(&ctx, c, r, outerR: outerR, innerR: innerR, line: line, face: face) }
        guard layer != .face else { return }

        // 正しい時刻の針(答え合わせ): 細い実線
        if let truth {
            drawHand(&ctx, c, truth.hour, innerR * 0.52, line * 1.4, pal.truth)
            drawHand(&ctx, c, truth.minute, innerR * 0.76, line * 1.2, pal.truth)
            if showSeconds { drawHand(&ctx, c, truth.second, innerR * 0.82, line, pal.truth) }
        }

        // この時計の針: 中抜きのカプセル
        hollowHand(&ctx, c, hands.hour, length: innerR * 0.52, tail: innerR * 0.16, width: innerR * 0.075, pal: pal, fill: face, line: line)
        hollowHand(&ctx, c, hands.minute, length: innerR * 0.78, tail: innerR * 0.16, width: innerR * 0.06, pal: pal, fill: face, line: line)
        if showSeconds {
            hollowHand(&ctx, c, hands.second, length: innerR * 0.84, tail: innerR * 0.22, width: innerR * 0.028,
                       pal: pal, fill: face, line: line * 0.8)
        }
        // 中心: 二重の丸
        let hub = Path(ellipseIn: circle(c, innerR * 0.075))
        ctx.fill(hub, with: face)
        ctx.stroke(hub, with: .color(pal.ink), lineWidth: line)
        ctx.stroke(Path(ellipseIn: circle(c, innerR * 0.025)), with: .color(pal.ink), lineWidth: line)
    }

    /// 影・文字盤・ドーナツの縁・目盛り(動かない部分)。
    private func drawFace(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat, outerR: CGFloat, innerR: CGFloat,
                          line: CGFloat, face: GraphicsContext.Shading) {
        let pal = palette
        let disc = Path(ellipseIn: circle(c, outerR))
        let blur = r * 0.09, offset = r * 0.07
        for (color, d) in [(pal.shadowDark, offset), (pal.shadowLight, -offset)] {
            ctx.drawLayer { layer in
                layer.addFilter(.shadow(color: color, radius: blur, x: d, y: d))
                layer.fill(disc, with: .color(pal.surface))
            }
        }
        ctx.fill(disc, with: face)

        // ドーナツ型の縁(外と内の2本の輪郭)
        ctx.stroke(Path(ellipseIn: circle(c, outerR - line / 2)), with: .color(pal.ink), lineWidth: line)
        ctx.stroke(Path(ellipseIn: circle(c, innerR)), with: .color(pal.ink), lineWidth: line)

        // 1〜12時の位置: 二重の箱(3・6・9・12時は大きめ)
        for i in 0..<12 {
            let quarter = i % 3 == 0
            let length = innerR * (quarter ? 0.17 : 0.12)
            let width = innerR * (quarter ? 0.075 : 0.045)
            let outer = innerR * 0.9
            let box = CGRect(x: -width / 2, y: -outer, width: width, height: length)
            outline(&ctx, Path(box), at: c, angle: Double(i) * 30, pal: pal, fill: face, line: line)
        }
    }

    /// 12時方向を向いた形を angle だけ回し、文字盤と同じ塗りで埋めてから輪郭を描く(下の線を隠すため)。
    private func outline(_ ctx: inout GraphicsContext, _ shape: Path, at c: CGPoint, angle: Double,
                         pal: DialPalette, fill: GraphicsContext.Shading, line: CGFloat) {
        let t = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: CGFloat(angle * .pi / 180))
        let p = shape.applying(t)
        ctx.fill(p, with: fill)
        ctx.stroke(p, with: .color(pal.ink), style: StrokeStyle(lineWidth: line, lineJoin: .round))
    }

    private func hollowHand(_ ctx: inout GraphicsContext, _ c: CGPoint, _ angle: Double, length: CGFloat, tail: CGFloat,
                            width: CGFloat, pal: DialPalette, fill: GraphicsContext.Shading, line: CGFloat) {
        let rect = CGRect(x: -width / 2, y: -length, width: width, height: length + tail)
        outline(&ctx, Path(roundedRect: rect, cornerRadius: width / 2), at: c, angle: angle, pal: pal, fill: fill, line: line)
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

/// 文字盤の色。ライトモードは明るい地に黒い線、ダークモードは暗い地に白い線。
/// 文字盤は地(surface)と同じ色にして、明暗2つの影で浮き出させる。
struct DialPalette {
    /// 画面の地の色(文字盤もこの色)
    let surface: Color
    let ink: Color
    let truth: Color
    let shadowLight: Color
    let shadowDark: Color

    init(_ scheme: ColorScheme) {
        let dark = scheme == .dark
        surface = Self.surface(scheme)
        ink = dark ? .white : Color(hex: 0x111111)
        truth = dark ? Color(hex: 0x6C9CFF).opacity(0.8) : Color(hex: 0x2A63C9).opacity(0.6)
        shadowLight = dark ? Color(hex: 0x3E4148) : .white
        shadowDark = dark ? .black.opacity(0.9) : Color(hex: 0xA7ABB8)
    }

    /// ニューモーフィズムが効くよう、ライトは真っ白でなく淡い灰色、ダークは真っ黒でなく墨色。
    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x232428) : Color(hex: 0xE9EAEE)
    }

    /// 画面上のカードの色
    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x2E3035) : Color(hex: 0xF7F7F9)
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
