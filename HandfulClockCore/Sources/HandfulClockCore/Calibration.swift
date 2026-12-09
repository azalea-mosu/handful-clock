import Foundation

/// 時計の「狂い方」を決める定数。値を変えるとずれ方の味付けが変わる。
/// 単位: 時間は秒、歩度(rate)は「秒/日」(+で進み、−で遅れ)。
public enum Calibration {
    public static let day: Double = 86_400
    public static let hour: Double = 3_600

    // MARK: 機械式(手巻き・自動巻き)

    /// 完全に巻いた状態から止まるまでの時間(パワーリザーブ)。
    public static let powerReserve: Double = 42 * hour
    /// 竜頭のクリック何回で空から全巻きになるか。
    public static let crownClicksForFullWind: Double = 120
    /// これ未満のゼンマイ残量ではテンプが動き出せない。
    public static let mainspringStartThreshold: Double = 0.004
    /// 28,800 振動/時 = 1秒に8ビート(秒針が1秒を8分割して流れる)。
    public static let beatsPerSecond: Double = 8
    /// 時計個体差(歩度のオフセット)の最大幅。
    public static let mechanicalIndividualSpread: Double = 6
    /// 姿勢差・ゆらぎ(Ornstein–Uhlenbeck 過程)の標準偏差と時定数。
    public static let mechanicalNoiseSigma: Double = 3
    public static let noiseTau: Double = 2 * hour
    /// 温度係数(秒/日/℃)と基準温度。冷えると進む。
    public static let mechanicalTempCoefficient: Double = -0.3
    public static let mechanicalTempReference: Double = 26
    /// 振り角が落ち始めると判断するゼンマイ残量。
    public static let lowPowerThreshold: Double = 0.12

    // MARK: 自動巻き

    /// 標準的な歩行(100歩/分)で空から全巻きにするのに必要な歩数。
    public static let stepsForFullWind: Double = 6_000
    /// この時間以内に歩いていれば「腕に着けている」とみなす。
    public static let wornWindow: Double = 1 * hour
    /// 腕に着けているときのケース温度。
    public static let wristTemperature: Double = 31

    // MARK: クオーツ(電池式)

    public static let quartzIndividualSpread: Double = 0.4
    public static let quartzNoiseSigma: Double = 0.05
    /// 水晶振動子の温度特性: −0.034 ppm/℃² × (T − 25)²
    public static let quartzParabolic: Double = -0.034
    public static let quartzTurnover: Double = 25
    /// 電圧低下 1V あたりの周波数ずれ(ppm)。
    public static let quartzVoltagePPMPerVolt: Double = -20
    public static let quartzNominalVoltage: Double = 2.95
    /// 電池寿命予告(2秒運針)が始まる電圧。
    public static let endOfLifeVoltage: Double = 2.45
    /// ステップモーターが運針を取りこぼし始める電圧と、ほぼ全滅する幅。
    public static let skipStartVoltage: Double = 2.30
    public static let skipFullRange: Double = 0.25
    /// これ未満ではモーターが回らず止まる。
    public static let stopVoltage: Double = 2.05
    /// 電池の消費割合 → 電圧(リチウム電池の平坦な放電曲線と、最後の急降下)。
    public static let dischargeCurve: [(used: Double, volts: Double)] = [
        (0.00, 3.10), (0.05, 3.00), (0.70, 2.90), (0.85, 2.75),
        (0.92, 2.50), (0.96, 2.30), (0.99, 2.10), (1.00, 1.90),
    ]
    public static let defaultBatteryLife: Double = 7 * day

    // MARK: 室温(季節と1日の変化)

    /// 1年を通した室温の平均。
    public static let annualMeanTemperature: Double = 17
    /// 季節による振れ幅(夏 +8℃、冬 −8℃)。
    public static let seasonalAmplitude: Double = 8
    /// 1年で最も暑い日(1月1日を0日目として数えた日数。北半球の8月5日ごろ)。
    /// 南半球で使うなら半年ずらして 34 にする。
    public static let warmestDayOfYear: Double = 216
    /// 1日の中での振れ幅(15時に +5℃、3時に −5℃)。
    public static let dailyAmplitude: Double = 5
    public static let tropicalYear: Double = 365.2422

    // MARK: 記録

    /// ずれの履歴を取る間隔と、保持する最大点数。
    public static let historyInterval: Double = 5 * 60
    public static let historyLimit = 2_000
    public static let logLimit = 100
    /// シミュレーションの1ステップの最大幅。
    public static let maxStep: Double = 60
    /// 長時間の追いつき計算で使うステップ数の上限。
    public static let maxStepsPerAdvance: Double = 20_000
}
