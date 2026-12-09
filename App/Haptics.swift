import UIKit

/// 竜頭の手応え。
@MainActor
enum Haptics {
    private static let ratchet = UIImpactFeedbackGenerator(style: .rigid)
    private static let detent = UISelectionFeedbackGenerator()
    private static let slip = UIImpactFeedbackGenerator(style: .soft)
    private static let thunk = UIImpactFeedbackGenerator(style: .heavy)
    private static let notice = UINotificationFeedbackGenerator()

    static func prepare() {
        ratchet.prepare()
        detent.prepare()
        slip.prepare()
    }

    /// ゼンマイを巻くカチッ。残量が多いほど硬く感じるように強くする。
    static func windClick(mainspring: Double) {
        ratchet.impactOccurred(intensity: 0.45 + 0.5 * mainspring)
        ratchet.prepare()
    }

    /// 巻き止まりで竜頭が空回りする感触。
    static func slipping() {
        slip.impactOccurred(intensity: 0.3)
        slip.prepare()
    }

    /// 時刻合わせで針を1分送るごとの軽いクリック。
    static func handDetent() {
        detent.selectionChanged()
        detent.prepare()
    }

    /// 竜頭を引く・押し込むときのコクッ。
    static func crownToggle() {
        thunk.impactOccurred(intensity: 0.8)
    }

    static func warning() {
        notice.notificationOccurred(.warning)
    }
}
