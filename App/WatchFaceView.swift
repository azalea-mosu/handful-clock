import HandfulClockCore
import SwiftUI

/// 文字盤と竜頭。竜頭は タップで引く/押す、上下ドラッグで巻く(引いた状態なら針を回す)。
/// 竜頭を引いている間は、文字盤をなぞって分針を回すこともできる。
struct WatchFaceView: View {
    @Environment(ClockStore.self) private var store
    @State private var crownDrag: CGFloat = 0
    /// ドラッグ中、まだ1クリックに満たない分(竜頭の見た目だけ回す)。
    @State private var dragFraction: Double = 0
    @State private var dialAngle: Double?

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width / 1.16, geo.size.height)
            let watch = store.watch
            HStack(spacing: 0) {
                dial(watch: watch, side: side)
                    .frame(width: side, height: side)
                crown(pulled: watch.crownPulled, side: side)
                    .offset(x: -side * 0.01)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1.16, contentMode: .fit)
    }

    // MARK: 文字盤

    private func dial(watch: Watch, side: CGFloat) -> some View {
        DialView(kind: watch.kind, hands: watch.handAngles(),
                 truth: store.reveal ? HandAngles.trueTime(at: store.now) : nil,
                 mainspring: watch.kind.isMechanical ? watch.mainspring : nil)
            .contentShape(Circle())
            .gesture(dialGesture(side: side), including: watch.crownPulled ? .all : .none)
            .accessibilityElement()
            .accessibilityLabel("この時計は \(Fmt.time(watch.displayedTime))")
            .accessibilityValue(store.reveal ? Fmt.deviation(watch.deviation(at: store.now)) : "")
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

    /// 竜頭。タイマーアプリの回転ピッカーのように、円筒のギザギザが上下で薄れて消えていく。
    private func crown(pulled: Bool, side: CGFloat) -> some View {
        let w = side * 0.075, h = side * 0.3
        let stemW = side * 0.03
        return HStack(spacing: 0) {
            // 軸(引き出すと伸びる)
            Rectangle()
                .fill(DialPalette.frame)
                .overlay(Rectangle().strokeBorder(DialPalette.ink, lineWidth: side * 0.006))
                .frame(width: stemW + (pulled ? w * 0.6 : 0), height: h * 0.16)
            CrownWheel(phase: store.crownPhase + dragFraction)
                .frame(width: w, height: h)
        }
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
                // 押し込んだ状態では下向きには回らない(巻く方向だけ)
                let canTurnDown = store.watch.crownPulled
                dragFraction = Double(canTurnDown ? delta / detent : max(0, delta / detent))
                    .truncatingRemainder(dividingBy: 1)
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
            .onEnded { _ in
                crownDrag = 0
                dragFraction = 0
            }
    }
}

/// 竜頭のギザギザを円筒に見立てて描く。中央ほど濃く太く、上下へ行くほど詰まって薄れる。
/// phase は回した量(1 = 1クリック)。
struct CrownWheel: View {
    var phase: Double

    var body: some View {
        Canvas { ctx, size in
            let ink = DialPalette.ink
            let line = max(1, size.width * 0.08)
            let rect = CGRect(origin: .zero, size: size)
            ctx.fill(Path(rect), with: .color(DialPalette.frame))
            // 左右の輪郭
            for x in [line / 2, size.width - line / 2] {
                var p = Path()
                p.move(to: CGPoint(x: x, y: 0))
                p.addLine(to: CGPoint(x: x, y: size.height))
                ctx.stroke(p, with: .color(ink), lineWidth: line)
            }
            // ギザギザ: 15°ごと、1クリックで半目盛り(7.5°)回る
            let radius = size.height / 2
            let shift = (phase * 7.5).truncatingRemainder(dividingBy: 15)
            for k in -7...7 {
                let deg = Double(k) * 15 + shift
                guard abs(deg) < 88 else { continue }
                let a = CGFloat(deg * .pi / 180)
                let y = radius - radius * sin(a)
                let depth = cos(a)
                var p = Path()
                p.move(to: CGPoint(x: size.width * 0.22, y: y))
                p.addLine(to: CGPoint(x: size.width * 0.78, y: y))
                ctx.stroke(p, with: .color(ink.opacity(0.25 + 0.75 * depth)),
                           lineWidth: max(0.5, size.height * 0.018 * depth))
            }
        }
        // 上下をフェードさせる
        .mask(LinearGradient(stops: [
            .init(color: .clear, location: 0),
            .init(color: .black, location: 0.3),
            .init(color: .black, location: 0.7),
            .init(color: .clear, location: 1),
        ], startPoint: .top, endPoint: .bottom))
    }
}
