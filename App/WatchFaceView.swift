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
}
