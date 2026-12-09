import Foundation
import HandfulClockCore
import Observation

/// 保存される状態。3種類の時計はどれを表示していても裏で同時に狂い続ける。
struct AppState: Codable {
    var watches: [Watch]
    var selected: MovementKind = .automatic
    /// ずれの誇張倍率(1 = 実機並み)。
    var exaggeration: Double = 10
    /// 答え合わせ(正しい時刻の針とずれの数字)を表示するか。
    var reveal = true
    /// 歩数計の履歴をどこまで取り込んだか。
    var pedometerSyncedUntil: Double

    static func fresh(at t: Double) -> AppState {
        AppState(watches: MovementKind.allCases.map { Watch(kind: $0, at: t) }, pedometerSyncedUntil: t)
    }
}

@MainActor
@Observable
final class ClockStore {
    private(set) var state: AppState
    /// 画面更新用の現在時刻。
    private(set) var now: Double
    private(set) var stepsToday: Double = 0
    var pedometerDenied = false

    @ObservationIgnored private let pedometer = PedometerService()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastSave: Double = 0
    @ObservationIgnored private var syncing = false

    init() {
        let t = Date().timeIntervalSince1970
        now = t
        state = Self.load() ?? .fresh(at: t)
    }

    var context: SimulationContext {
        SimulationContext(exaggeration: state.exaggeration, timeZone: .current)
    }

    var watch: Watch { state.watches.first { $0.kind == state.selected }! }

    var selected: MovementKind {
        get { state.selected }
        set { state.selected = newValue }
    }

    var exaggeration: Double {
        get { state.exaggeration }
        set { state.exaggeration = newValue }
    }

    var reveal: Bool {
        get { state.reveal }
        set { state.reveal = newValue }
    }

    // MARK: ライフサイクル

    /// フォアグラウンドに戻ったとき: 閉じていた間の歩数を取り込んで追いつき、毎フレームの更新を始める。
    func becameActive() async {
        Haptics.prepare()
        pedometerDenied = PedometerService.isDenied
        await catchUp()
        pedometer.startLive { [weak self] steps, cadence in
            self?.absorbLiveSteps(steps, cadence: cadence)
        }
        stepsToday = await pedometer.stepsToday()
        startTimer()
    }

    func enteredBackground() {
        timer?.invalidate()
        timer = nil
        pedometer.stopLive()
        tick()
        state.pedometerSyncedUntil = now
        save()
    }

    private func catchUp() async {
        guard !syncing else { return }
        syncing = true
        defer { syncing = false }
        let t = Date().timeIntervalSince1970
        let from = Date(timeIntervalSince1970: state.pedometerSyncedUntil)
        let samples = await pedometer.history(from: from, to: Date(timeIntervalSince1970: t))
        let ctx = context
        for i in state.watches.indices {
            state.watches[i].advance(to: t, context: ctx, steps: samples)
        }
        state.pedometerSyncedUntil = t
        now = t
        save()
    }

    private func startTimer() {
        timer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func tick() {
        let t = Date().timeIntervalSince1970
        let ctx = context
        for i in state.watches.indices {
            let before = state.watches[i].condition
            state.watches[i].advance(to: t, context: ctx)
            let after = state.watches[i].condition
            if after != before, !after.isRunning, before.isRunning, state.watches[i].kind == state.selected {
                Haptics.warning()
            }
        }
        now = t
        if t - lastSave > 30 { save() }
    }

    private func absorbLiveSteps(_ steps: Double, cadence: Double) {
        let t = Date().timeIntervalSince1970
        for i in state.watches.indices {
            state.watches[i].advance(to: t, context: context)
            state.watches[i].absorbSteps(steps, cadence: cadence, at: t)
        }
        state.pedometerSyncedUntil = t
        stepsToday += steps
    }

    // MARK: 操作(表示中の時計に対して)

    private func mutate(_ body: (inout Watch, Double) -> Void) {
        let t = Date().timeIntervalSince1970
        guard let i = state.watches.firstIndex(where: { $0.kind == state.selected }) else { return }
        state.watches[i].advance(to: t, context: context)
        body(&state.watches[i], t)
        now = t
    }

    func windCrown() {
        var result = CrownWindResult.unavailable
        mutate { w, t in result = w.windByCrown(at: t) }
        switch result {
        case .wound: Haptics.windClick(mainspring: watch.mainspring)
        case .slipping: Haptics.slipping()
        case .unavailable: break
        }
    }

    func toggleCrown() {
        mutate { w, t in
            if w.crownPulled { w.pushCrown(at: t) } else { w.pullCrown(at: t) }
        }
        Haptics.crownToggle()
        save()
    }

    func turnHands(by seconds: Double) {
        mutate { w, _ in w.turnHands(by: seconds) }
    }

    func removeBattery() {
        mutate { w, t in w.removeBattery(at: t) }
        Haptics.crownToggle()
        save()
    }

    func insertBattery() {
        mutate { w, t in w.insertBattery(at: t) }
        Haptics.crownToggle()
        save()
    }

    func setRegulator(_ value: Double) {
        mutate { w, _ in w.regulator = value }
    }

    func setBatteryLife(_ value: Double) {
        mutate { w, _ in w.batteryLife = value }
    }

    /// 選んでいる時計を新品に交換する。
    func replaceWatch() {
        let t = Date().timeIntervalSince1970
        guard let i = state.watches.firstIndex(where: { $0.kind == state.selected }) else { return }
        state.watches[i] = Watch(kind: state.selected, at: t)
        save()
    }

    // MARK: 保存

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("handful-clock.json")
    }

    private static func load() -> AppState? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(AppState.self, from: data)
    }

    func save() {
        lastSave = now
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: Self.fileURL, options: .atomic)
    }
}
