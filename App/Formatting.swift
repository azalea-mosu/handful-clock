import Foundation
import HandfulClockCore

enum Fmt {
    /// ずれを「+12.3秒 進み」のような文字列に。
    static func deviation(_ s: Double) -> String {
        let a = abs(s)
        let word = s >= 0 ? "進み" : "遅れ"
        let sign = s >= 0 ? "+" : "−"
        if a < 0.05 { return "ぴったり" }
        return "\(sign)\(duration(a)) \(word)"
    }

    static func duration(_ a: Double) -> String {
        if a < 60 { return String(format: "%.1f秒", a) }
        if a < 3600 { return "\(Int(a) / 60)分\(Int(a) % 60)秒" }
        return "\(Int(a) / 3600)時間\(Int(a) % 3600 / 60)分"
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
