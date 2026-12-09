import CoreMotion
import Foundation
import HandfulClockCore

/// iPhone の歩数計。自動巻きローターの「腕の動き」の代わりに使う。
/// CoreMotion は過去7日分の歩数を後から取り出せるので、
/// アプリを閉じていた間に歩いた分もさかのぼってゼンマイに反映できる。
final class PedometerService {
    private let pedometer = CMPedometer()
    private var liveStart: Date?
    private var lastLiveSteps: Double = 0

    static var isAvailable: Bool { CMPedometer.isStepCountingAvailable() }

    static var isDenied: Bool {
        let s = CMPedometer.authorizationStatus()
        return s == .denied || s == .restricted
    }

    /// from〜to の歩数を1時間ごとの区間で返す(区間ごとの歩行ペースで巻き上げ効率が変わるため)。
    func history(from: Date, to: Date) async -> [StepSample] {
        guard Self.isAvailable else { return [] }
        let oldest = to.addingTimeInterval(-7 * 86_400)
        var start = max(from, oldest)
        var samples: [StepSample] = []
        while start < to {
            let end = min(to, start.addingTimeInterval(3_600))
            if let steps = await query(from: start, to: end), steps > 0 {
                samples.append(StepSample(start: start.timeIntervalSince1970, end: end.timeIntervalSince1970, steps: steps))
            }
            start = end
        }
        return samples
    }

    private func query(from: Date, to: Date) async -> Double? {
        await withCheckedContinuation { cont in
            pedometer.queryPedometerData(from: from, to: to) { data, _ in
                cont.resume(returning: data?.numberOfSteps.doubleValue)
            }
        }
    }

    /// 歩くたびに (増えた歩数, 歩行ペース[歩/分]) を通知する。
    func startLive(onSteps: @escaping (Double, Double) -> Void) {
        guard Self.isAvailable, liveStart == nil else { return }
        let start = Date()
        liveStart = start
        lastLiveSteps = 0
        pedometer.startUpdates(from: start) { [weak self] data, _ in
            guard let self, let data else { return }
            let total = data.numberOfSteps.doubleValue
            let delta = total - self.lastLiveSteps
            self.lastLiveSteps = total
            // currentCadence は 歩/秒
            let cadence = (data.currentCadence?.doubleValue ?? 1.6) * 60
            if delta > 0 {
                DispatchQueue.main.async { onSteps(delta, cadence) }
            }
        }
    }

    func stopLive() {
        pedometer.stopUpdates()
        liveStart = nil
    }

    /// 今日の歩数(表示用)。
    func stepsToday() async -> Double {
        guard Self.isAvailable else { return 0 }
        let start = Calendar.current.startOfDay(for: Date())
        return await query(from: start, to: Date()) ?? 0
    }
}
