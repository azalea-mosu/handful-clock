import Foundation
import HandfulClockCore

enum Fmt {
    /// ずれを ±hh:mm:ss に(+ は進み、− は遅れ)。
    static func deviation(_ s: Double) -> String {
        let total = Int(abs(s).rounded())
        let sign = total == 0 ? "±" : (s > 0 ? "+" : "−")
        return String(format: "%@%02d:%02d:%02d", sign, total / 3600, total % 3600 / 60, total % 60)
    }

    static func rate(_ r: Double) -> String {
        String(format: "%@%.1f秒/日", r >= 0 ? "+" : "−", abs(r))
    }

    static func percent(_ x: Double) -> String { "\(Int((x * 100).rounded()))%" }

    static func volts(_ v: Double) -> String { String(format: "%.2fV", v) }

    static func hours(_ s: Double) -> String { String(format: "%.1f時間", s / 3600) }

    static let clock: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "H:mm:ss"
        return f
    }()

    static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M/d H:mm"
        return f
    }()

    /// 季節の名前(北半球)。
    static func season(_ t: Double) -> String {
        switch Calendar.current.component(.month, from: Date(timeIntervalSince1970: t)) {
        case 3...5: return "春"
        case 6...8: return "夏"
        case 9...11: return "秋"
        default: return "冬"
        }
    }

    static func time(_ t: Double) -> String { clock.string(from: Date(timeIntervalSince1970: t)) }
    static func stamp(_ t: Double) -> String { stamp.string(from: Date(timeIntervalSince1970: t)) }
}

extension MovementKind {
    var label: String {
        switch self {
        case .handWound: return "手巻き"
        case .automatic: return "自動巻き"
        case .quartz: return "クオーツ"
        }
    }

    var dialCaption: String {
        switch self {
        case .handWound: return "HAND-WOUND · 28800 vph"
        case .automatic: return "AUTOMATIC · 28800 vph"
        case .quartz: return "QUARTZ · 32768 Hz"
        }
    }
}

extension Condition {
    var label: String {
        switch self {
        case .running: return "動作中"
        case .lowPower: return "動力わずか: 振り角が落ちて遅れ始めている"
        case .endOfLife: return "電池寿命予告: 秒針が2秒ごとに動いている"
        case .skipping: return "電圧不足: モーターが運針を取りこぼしている"
        case .settingTime: return "竜頭を引き出し中: 秒針は止まっています"
        case .unwound: return "停止: ゼンマイがほどけきった"
        case .batteryDead: return "停止: 電池切れ"
        case .noBattery: return "停止: 電池が入っていない"
        }
    }

    var isWarning: Bool { self != .running }

    /// ウィジェット用の短い表記。
    var shortLabel: String {
        switch self {
        case .running: return "動作中"
        case .lowPower: return "ゼンマイ残りわずか"
        case .endOfLife: return "電池寿命予告"
        case .skipping: return "運針の取りこぼし"
        case .settingTime: return "時刻合わせ中"
        case .unwound: return "ゼンマイ切れで停止"
        case .batteryDead: return "電池切れで停止"
        case .noBattery: return "電池なし"
        }
    }
}

extension WatchEvent {
    var label: String {
        switch kind {
        case .created: return "時計が届いた(時刻は合わせてある)"
        case .crownWound: return "竜頭で巻き上げ \(Fmt.percent(from ?? 0)) → \(Fmt.percent(to ?? 0))"
        case .autoWound: return "歩いて自動巻き \(Fmt.percent(from ?? 0)) → \(Fmt.percent(to ?? 0))"
        case .fullyWound: return "巻き止まり(これ以上巻けない)"
        case .timeSet: return "時刻合わせ \(Fmt.deviation(from ?? 0)) → \(Fmt.deviation(to ?? 0))"
        case .batteryRemoved: return "電池を外した(\(Fmt.volts(from ?? 0)))"
        case .batteryInserted: return "新しい電池を入れた(\(Fmt.volts(to ?? 0)))"
        case .lowPower: return "ゼンマイ残りわずか、遅れ始めた"
        case .endOfLife: return "電池寿命予告(\(Fmt.volts(from ?? 0)))"
        case .skipping: return "運針の取りこぼしが始まった(\(Fmt.volts(from ?? 0)))"
        case .stopped: return "止まった"
        }
    }
}
