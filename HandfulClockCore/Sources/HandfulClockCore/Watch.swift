import Foundation

// MARK: - 型

public enum MovementKind: String, Codable, CaseIterable, Sendable {
    /// 手巻き: 竜頭を巻かないと止まる。
    case handWound
    /// 自動巻き: 歩くとローターが回ってゼンマイが巻かれる。竜頭でも巻ける。
    case automatic
    /// クオーツ(電池式): 電池の電圧が落ちると狂い、やがて止まる。
    case quartz

    public var isMechanical: Bool { self != .quartz }
}

public enum Condition: String, Codable, Sendable {
    case running
    /// 機械式: ゼンマイが残りわずかで振り角が落ち、遅れている。
    case lowPower
    /// クオーツ: 電池寿命予告(秒針が2秒ごとに動く)。
    case endOfLife
    /// クオーツ: 電圧不足でモーターが運針を取りこぼしている。
    case skipping
    /// 竜頭を引き出して時刻合わせ中(秒針停止)。
    case settingTime
    /// 機械式: ゼンマイがほどけきって停止。
    case unwound
    /// クオーツ: 電池切れで停止。
    case batteryDead
    /// クオーツ: 電池が入っていない。
    case noBattery

    public var isRunning: Bool {
        switch self {
        case .running, .lowPower, .endOfLife, .skipping: return true
        default: return false
        }
    }

    /// 自然に悪化したときにだけ記録するための深刻度。人の操作による状態は −1。
    var severity: Int {
        switch self {
        case .running: return 0
        case .lowPower, .endOfLife: return 1
        case .skipping: return 2
        case .unwound, .batteryDead: return 3
        case .settingTime, .noBattery: return -1
        }
    }
}

public enum EventKind: String, Codable, Sendable {
    case created
    case crownWound
    case autoWound
    case fullyWound
    case timeSet
    case batteryRemoved
    case batteryInserted
    case lowPower
    case endOfLife
    case skipping
    case stopped
}

public struct WatchEvent: Codable, Equatable, Sendable {
    public var time: Double
    public var kind: EventKind
    /// その時点のずれ(秒)。
    public var deviation: Double
    /// 変化前・変化後の値(巻き上げ量、ずれ、電圧など。種類による)。
    public var from: Double?
    public var to: Double?
}

public struct DeviationSample: Codable, Equatable, Sendable {
    public var time: Double
    public var deviation: Double
}

/// 歩数計から得た一定区間の歩数。
public struct StepSample: Codable, Equatable, Sendable {
    public var start: Double
    public var end: Double
    public var steps: Double

    public init(start: Double, end: Double, steps: Double) {
        self.start = start
        self.end = end
        self.steps = steps
    }

    public var cadence: Double {
        let minutes = (end - start) / 60
        return minutes > 0 ? steps / minutes : 0
    }
}

public struct SimulationContext: Sendable {
    /// ずれを何倍に誇張するか(1 = 実機並み)。
    public var exaggeration: Double
    public var timeZone: TimeZone

    public init(exaggeration: Double = 10, timeZone: TimeZone = .current) {
        self.exaggeration = exaggeration
        self.timeZone = timeZone
    }
}

/// 歩度(秒/日)の内訳。total は誇張後の値。
public struct RateBreakdown: Equatable, Sendable {
    /// 機械式: 振り角(等時性)による分 / クオーツ: 電圧による分
    public var primary: Double
    public var temperature: Double
    public var positional: Double
    public var individual: Double
    public var regulator: Double
    public var exaggeration: Double
    public var celsius: Double

    public var raw: Double { primary + temperature + positional + individual + regulator }
    public var total: Double { raw * exaggeration }
}

public struct HandAngles: Equatable, Sendable {
    /// 12時を0°として時計回りの角度。
    public var hour: Double
    public var minute: Double
    public var second: Double

    public init(hour: Double, minute: Double, second: Double) {
        self.hour = hour
        self.minute = minute
        self.second = second
    }
}

public enum CrownWindResult: Equatable, Sendable {
    case wound
    /// 巻き止まり。これ以上巻けない(スリップ)。
    case slipping
    /// 巻けない(クオーツ、または竜頭を引き出している)。
    case unavailable
}

public struct Battery: Codable, Equatable, Sendable {
    /// 消費した割合 0…1
    public var used: Double
}

// MARK: - Watch

public struct Watch: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var kind: MovementKind
    /// 針が指している時刻(1970年からの秒)。正しい時刻とは別に進む。
    public var displayedTime: Double
    /// 最後にシミュレーションした実時刻。
    public var lastUpdate: Double
    public private(set) var crownPulled = false
    /// 個体差(秒/日)。製造時に決まる。
    public var individualOffset: Double
    /// 緩急針/トリマーによる調整(秒/日)。
    public var regulator: Double = 0
    /// 姿勢差・ゆらぎの現在値(秒/日)。
    public private(set) var positionalNoise: Double = 0
    /// 機械式: ゼンマイ残量 0…1
    public var mainspring: Double
    /// 自動巻き: 最後に歩いた時刻。
    public private(set) var lastWornAt: Double?
    /// クオーツ: 電池
    public private(set) var battery: Battery?
    public var batteryLife: Double
    public private(set) var condition: Condition = .running
    public private(set) var log: [WatchEvent] = []
    public private(set) var history: [DeviationSample] = []

    var rng: SplitMix64
    var lastSampleTime: Double
    var setStartDeviation: Double?

    // MARK: 生成

    public init(kind: MovementKind, at t: Double, seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        var rng = SplitMix64(seed: seed)
        let spread = kind.isMechanical ? Calibration.mechanicalIndividualSpread : Calibration.quartzIndividualSpread
        self.id = UUID()
        self.kind = kind
        self.displayedTime = t
        self.lastUpdate = t
        self.individualOffset = (rng.unit() * 2 - 1) * spread
        self.rng = rng
        self.lastSampleTime = t
        self.batteryLife = Calibration.defaultBatteryLife
        switch kind {
        case .handWound:
            mainspring = 0.75
        case .automatic:
            mainspring = 1.0
        case .quartz:
            mainspring = 0
            // 新品の時計に入っているのは寿命の短い「モニター電池」。
            battery = Battery(used: 0.6)
        }
        condition = computeCondition()
        record(.created, at: t)
        history.append(DeviationSample(time: t, deviation: 0))
    }

    // MARK: 状態の参照

    /// ずれ(秒)。+は進み、−は遅れ。文字盤は12時間で一周するので ±6時間に丸める。
    public func deviation(at t: Double) -> Double {
        Watch.wrap(displayedTime - t)
    }

    static func wrap(_ d: Double) -> Double {
        let half = 12 * Calibration.hour
        var r = (d + half / 2).truncatingRemainder(dividingBy: half)
        if r < 0 { r += half }
        return r - half / 2
    }

    public var voltage: Double? {
        battery.map { Physics.voltage(used: $0.used) }
    }

    public var amplitude: Double? {
        kind.isMechanical ? Physics.amplitude(mainspring: mainspring) : nil
    }

    /// 機械式: 止まるまでの残り時間(秒)。
    public var powerReserveRemaining: Double? {
        kind.isMechanical ? mainspring * Calibration.powerReserve : nil
    }

    public func isWorn(at t: Double) -> Bool {
        guard kind == .automatic, let w = lastWornAt else { return false }
        return t - w < Calibration.wornWindow
    }

    public func temperature(at t: Double, context: SimulationContext) -> Double {
        isWorn(at: t) ? Calibration.wristTemperature : Physics.ambientTemperature(at: t, timeZone: context.timeZone)
    }

    public func rateBreakdown(at t: Double, context: SimulationContext) -> RateBreakdown {
        let celsius = temperature(at: t, context: context)
        let primary: Double
        let temp: Double
        if kind.isMechanical {
            primary = Physics.isochronismError(amplitude: Physics.amplitude(mainspring: mainspring))
            temp = Calibration.mechanicalTempCoefficient * (celsius - Calibration.mechanicalTempReference)
        } else {
            let v = voltage ?? 0
            primary = Physics.ppmToSecondsPerDay(Calibration.quartzVoltagePPMPerVolt * max(0, Calibration.quartzNominalVoltage - v))
            let dT = celsius - Calibration.quartzTurnover
            temp = Physics.ppmToSecondsPerDay(Calibration.quartzParabolic * dT * dT)
        }
        return RateBreakdown(
            primary: primary, temperature: temp, positional: positionalNoise,
            individual: individualOffset, regulator: regulator,
            exaggeration: context.exaggeration, celsius: celsius
        )
    }

    /// 針の角度。機械式は1秒8ビートで流れ、クオーツは1秒ごと(寿命予告中は2秒ごと)に動く。
    public func handAngles(timeZone: TimeZone = .current) -> HandAngles {
        let offset = Double(timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: displayedTime)))
        var local = (displayedTime + offset).truncatingRemainder(dividingBy: 12 * Calibration.hour)
        if local < 0 { local += 12 * Calibration.hour }
        let whole = local.rounded(.down)
        var seconds = local - (whole - whole.truncatingRemainder(dividingBy: 60))
        if kind.isMechanical {
            seconds = (seconds * Calibration.beatsPerSecond).rounded(.down) / Calibration.beatsPerSecond
        } else {
            seconds = seconds.rounded(.down)
            if condition == .endOfLife || condition == .skipping {
                seconds = (seconds / 2).rounded(.down) * 2
            }
        }
        let minutesTotal = (whole / 60).rounded(.down)
        let minutes = minutesTotal.truncatingRemainder(dividingBy: 60) + seconds / 60
        let hours = (minutesTotal / 60).rounded(.down) + minutes / 60
        return HandAngles(hour: hours * 30, minute: minutes * 6, second: seconds * 6)
    }

    // MARK: シミュレーション

    /// 実時刻 t まで時計を進める。steps は歩数計の記録(自動巻きのみ使う)。
    /// アプリを閉じていた間の分も、この呼び出し1回で追いつける。
    public mutating func advance(to t: Double, context: SimulationContext, steps: [StepSample] = []) {
        let start = lastUpdate
        let span = t - start
        guard span > 0 else { return }
        let stepWidth = max(Calibration.maxStep, span / Calibration.maxStepsPerAdvance)
        let n = max(1, Int((span / stepWidth).rounded(.up)))
        let dt = span / Double(n)
        let samples = kind == .automatic ? steps.filter { $0.end > start && $0.start < t && $0.steps > 0 }
            .sorted { $0.start < $1.start } : []
        var first = 0
        for i in 0..<n {
            let a = start + dt * Double(i)
            let b = i == n - 1 ? t : a + dt
            var chunkSteps = 0.0
            var weightedCadence = 0.0
            while first < samples.count && samples[first].end <= a { first += 1 }
            var k = first
            while k < samples.count && samples[k].start < b {
                let s = samples[k]
                let duration = s.end - s.start
                let share = duration > 0 ? (min(b, s.end) - max(a, s.start)) / duration : (s.start >= a ? 1 : 0)
                if share > 0 {
                    chunkSteps += s.steps * share
                    weightedCadence += s.steps * share * s.cadence
                }
                k += 1
            }
            if chunkSteps > 0 {
                absorbSteps(chunkSteps, cadence: weightedCadence / chunkSteps, at: b)
            }
            step(dt: b - a, endingAt: b, context: context)
        }
        lastUpdate = t
    }

    /// 歩いた分だけ自動巻きローターがゼンマイを巻く。
    public mutating func absorbSteps(_ steps: Double, cadence: Double, at t: Double) {
        guard kind == .automatic, steps > 0 else { return }
        lastWornAt = max(lastWornAt ?? t, t)
        let before = mainspring
        let gain = steps * Physics.rotorEfficiency(cadence: cadence) / Calibration.stepsForFullWind
        mainspring = min(1, mainspring + gain)
        let applied = mainspring - before
        guard applied > 0 else { return }
        if let i = log.indices.last, log[i].kind == .autoWound, t - log[i].time < Calibration.hour {
            log[i].to = mainspring
        } else {
            record(.autoWound, at: t, from: before, to: mainspring)
        }
        refreshCondition(at: t)
    }

    mutating func step(dt: Double, endingAt t: Double, context: SimulationContext) {
        // 姿勢差・ゆらぎ(Ornstein–Uhlenbeck 過程)
        let sigma = kind.isMechanical ? Calibration.mechanicalNoiseSigma : Calibration.quartzNoiseSigma
        let tau = Calibration.noiseTau
        positionalNoise += -positionalNoise * dt / tau + sigma * (2 * dt / tau).squareRoot() * rng.gaussian()

        if condition.isRunning {
            let rate = rateBreakdown(at: t, context: context).total
            let advance = dt * (1 + rate / Calibration.day)
            if kind.isMechanical {
                displayedTime += advance
                mainspring = max(0, mainspring - dt / Calibration.powerReserve)
            } else {
                let p = Physics.skipProbability(voltage: voltage ?? 0)
                if p > 0 && dt <= 2 {
                    // 1秒ごとのパルスを確率的に取りこぼす(秒針がその場で止まる)。
                    let crossed = Int((displayedTime + advance).rounded(.down) - displayedTime.rounded(.down))
                    displayedTime += advance
                    for _ in 0..<max(0, crossed) where rng.unit() < p {
                        displayedTime -= 1
                    }
                } else {
                    displayedTime += advance * (1 - p)
                }
            }
        }
        if var b = battery {
            b.used = min(1, b.used + dt / batteryLife)
            battery = b
        }
        refreshCondition(at: t)

        if t - lastSampleTime >= Calibration.historyInterval {
            lastSampleTime = t
            history.append(DeviationSample(time: t, deviation: deviation(at: t)))
            if history.count > Calibration.historyLimit {
                // 古い記録から間引く(最新はそのまま残す)。
                history = history.enumerated().filter { $0.offset % 2 == 0 || $0.offset == history.count - 1 }.map(\.element)
            }
        }
    }

    // MARK: 人の操作

    /// 竜頭を巻く(1クリック = 約1/120巻き)。
    @discardableResult
    public mutating func windByCrown(clicks: Int = 1, at t: Double) -> CrownWindResult {
        guard kind.isMechanical, !crownPulled else { return .unavailable }
        if mainspring >= 1 {
            if !(log.last.map { $0.kind == .fullyWound && t - $0.time < 30 } ?? false) {
                record(.fullyWound, at: t, from: 1, to: 1)
            }
            return .slipping
        }
        let before = mainspring
        mainspring = min(1, mainspring + Double(clicks) / Calibration.crownClicksForFullWind)
        if let i = log.indices.last, log[i].kind == .crownWound, t - log[i].time < 5 {
            log[i].to = mainspring
            log[i].time = t
        } else {
            record(.crownWound, at: t, from: before, to: mainspring)
        }
        refreshCondition(at: t)
        return .wound
    }

    /// 竜頭を引き出す。秒針が止まる(ハック機能)。
    public mutating func pullCrown(at t: Double) {
        guard !crownPulled else { return }
        crownPulled = true
        setStartDeviation = deviation(at: t)
        refreshCondition(at: t)
    }

    /// 竜頭を引き出した状態で針を回す(秒)。
    public mutating func turnHands(by seconds: Double) {
        guard crownPulled else { return }
        displayedTime += seconds
    }

    /// 竜頭を押し込む。時計が再び動き出す。
    public mutating func pushCrown(at t: Double) {
        guard crownPulled else { return }
        crownPulled = false
        record(.timeSet, at: t, from: setStartDeviation, to: deviation(at: t))
        setStartDeviation = nil
        refreshCondition(at: t)
    }

    /// 裏蓋を開けて電池を外す。時計は止まる。
    public mutating func removeBattery(at t: Double) {
        guard kind == .quartz, let v = voltage else { return }
        battery = nil
        record(.batteryRemoved, at: t, from: v)
        refreshCondition(at: t)
    }

    /// 新しい電池を入れる。
    public mutating func insertBattery(at t: Double) {
        guard kind == .quartz, battery == nil else { return }
        battery = Battery(used: 0)
        record(.batteryInserted, at: t, to: voltage)
        refreshCondition(at: t)
    }

    // MARK: 予測

    /// 歩かず、誰も触らなかった場合の時刻 t の姿(ウィジェットのタイムライン用)。
    public func projected(to t: Double, context: SimulationContext) -> Watch {
        var copy = self
        copy.advance(to: t, context: context)
        return copy
    }

    // MARK: 内部

    func computeCondition() -> Condition {
        if kind.isMechanical {
            if crownPulled { return .settingTime }
            if mainspring <= Calibration.mainspringStartThreshold { return .unwound }
            if mainspring < Calibration.lowPowerThreshold { return .lowPower }
            return .running
        }
        guard let v = voltage else { return .noBattery }
        if v < Calibration.stopVoltage { return .batteryDead }
        if crownPulled { return .settingTime }
        if v < Calibration.skipStartVoltage { return .skipping }
        if v < Calibration.endOfLifeVoltage { return .endOfLife }
        return .running
    }

    mutating func refreshCondition(at t: Double) {
        let new = computeCondition()
        defer { condition = new }
        guard new != condition, new.severity > 0, new.severity > condition.severity else { return }
        switch new {
        case .lowPower: record(.lowPower, at: t, from: mainspring)
        case .endOfLife: record(.endOfLife, at: t, from: voltage)
        case .skipping: record(.skipping, at: t, from: voltage)
        case .unwound, .batteryDead: record(.stopped, at: t, from: kind.isMechanical ? mainspring : voltage)
        default: break
        }
    }

    mutating func record(_ kind: EventKind, at t: Double, from: Double? = nil, to: Double? = nil) {
        log.append(WatchEvent(time: t, kind: kind, deviation: deviation(at: t), from: from, to: to))
        if log.count > Calibration.logLimit { log.removeFirst(log.count - Calibration.logLimit) }
    }
}
