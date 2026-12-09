import Foundation

/// 時計内部の物理モデル(状態を持たない純粋関数)。
public enum Physics {
    // MARK: 機械式

    /// ゼンマイ残量(0…1)からテンプの振り角(度)。
    /// 全巻きで約310°、残量が減るとトルクが落ちて振り角も落ちる。
    public static func amplitude(mainspring w: Double) -> Double {
        150 + 160 * (1 - exp(-max(0, w) / 0.18))
    }

    /// 振り角による歩度の変化(等時性の崩れ)。秒/日。
    /// 270°付近で正確、それより大きいとわずかに進み、220°台を割ると急に遅れる。
    public static func isochronismError(amplitude a: Double) -> Double {
        let linear = 0.05 * (a - 270)
        let collapse = a < 225 ? 0.012 * (225 - a) * (225 - a) : 0
        return linear - collapse
    }

    /// 歩行ペース(歩/分)による自動巻きローターの巻き上げ効率。
    /// ゆっくり歩くとローターがあまり回らず、走ると良く回る。
    public static func rotorEfficiency(cadence: Double) -> Double {
        min(1.4, max(0.3, cadence / 100))
    }

    // MARK: クオーツ

    /// 電池の消費割合(0…1)から電圧。
    public static func voltage(used u: Double) -> Double {
        let curve = Calibration.dischargeCurve
        let u = min(1, max(0, u))
        for i in 1..<curve.count where u <= curve[i].used {
            let a = curve[i - 1], b = curve[i]
            return a.volts + (b.volts - a.volts) * (u - a.used) / (b.used - a.used)
        }
        return curve[curve.count - 1].volts
    }

    /// 1秒ごとの運針パルスをモーターが取りこぼす確率。
    public static func skipProbability(voltage v: Double) -> Double {
        min(1, max(0, (Calibration.skipStartVoltage - v) / Calibration.skipFullRange))
    }

    public static func ppmToSecondsPerDay(_ ppm: Double) -> Double {
        ppm * 1e-6 * Calibration.day
    }

    // MARK: 環境

    /// 室温の簡易モデル: 季節の変化(夏 25℃前後、冬 9℃前後)に、1日の変化(15時に最高、3時に最低)が重なる。
    /// 季節で平均温度が動くので、一度緩急針を合わせても、季節が変わればまたずれていく。
    public static func ambientTemperature(at t: Double, timeZone: TimeZone) -> Double {
        seasonalMeanTemperature(at: t, timeZone: timeZone) + dailySwing(at: t, timeZone: timeZone)
    }

    /// その日の平均室温(季節の分だけ)。
    public static func seasonalMeanTemperature(at t: Double, timeZone: TimeZone) -> Double {
        let days = localTime(t, timeZone) / Calibration.day
        let dayOfYear = days.truncatingRemainder(dividingBy: Calibration.tropicalYear)
        let phase = 2 * .pi * (dayOfYear - Calibration.warmestDayOfYear) / Calibration.tropicalYear
        return Calibration.annualMeanTemperature + Calibration.seasonalAmplitude * cos(phase)
    }

    static func dailySwing(at t: Double, timeZone: TimeZone) -> Double {
        let hour = localTime(t, timeZone).truncatingRemainder(dividingBy: Calibration.day) / Calibration.hour
        return Calibration.dailyAmplitude * sin(2 * .pi * (hour - 9) / 24)
    }

    static func localTime(_ t: Double, _ timeZone: TimeZone) -> Double {
        t + Double(timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: t)))
    }
}
