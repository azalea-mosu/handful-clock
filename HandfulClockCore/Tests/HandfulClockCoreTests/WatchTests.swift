import XCTest
@testable import HandfulClockCore

final class WatchTests: XCTestCase {
    let t0: Double = 1_765_000_000
    let h = Calibration.hour
    let ctx = SimulationContext(exaggeration: 1, timeZone: TimeZone(identifier: "Asia/Tokyo")!)

    // MARK: 物理モデル

    func testIsochronismIsAccurateMidRangeAndCollapsesWhenUnwound() {
        let full = Physics.isochronismError(amplitude: Physics.amplitude(mainspring: 1))
        let mid = Physics.isochronismError(amplitude: Physics.amplitude(mainspring: 0.4))
        let low = Physics.isochronismError(amplitude: Physics.amplitude(mainspring: 0.05))
        XCTAssertGreaterThan(full, 0, "全巻きでは振り角が大きくわずかに進む")
        XCTAssertLessThan(abs(mid), 3)
        XCTAssertLessThan(low, -10, "ほどけかけると急に遅れる")
    }

    func testDischargeCurveIsFlatThenFalls() {
        XCTAssertEqual(Physics.voltage(used: 0), 3.10, accuracy: 1e-9)
        XCTAssertGreaterThan(Physics.voltage(used: 0.6), 2.9)
        XCTAssertLessThan(Physics.voltage(used: 0.98), Calibration.skipStartVoltage)
        XCTAssertLessThan(Physics.voltage(used: 1), Calibration.stopVoltage)
    }

    func testSeasonalTemperature() {
        let tz = ctx.timeZone
        let summer: Double = 1_785_855_600 // 2026-08-05 0:00 JST
        let winter: Double = 1_770_130_800 // 2026-02-04 0:00 JST
        XCTAssertEqual(Physics.seasonalMeanTemperature(at: summer, timeZone: tz), 25, accuracy: 0.2)
        XCTAssertEqual(Physics.seasonalMeanTemperature(at: winter, timeZone: tz), 9, accuracy: 0.2)
        // 1日の中では 15時が最高、3時が最低
        XCTAssertEqual(Physics.ambientTemperature(at: summer + 15 * h, timeZone: tz), 30, accuracy: 0.2)
        XCTAssertEqual(Physics.ambientTemperature(at: winter + 3 * h, timeZone: tz), 4, accuracy: 0.2)
    }

    func testRegulatedInSummerDriftsAgainInWinter() {
        let summer: Double = 1_785_855_600
        let winter: Double = 1_770_130_800 + 365 * 24 * h // 翌年の冬
        // 夏に1日の平均歩度がゼロになるよう緩急針を合わせる(ゆらぎは除く)
        var w = Watch(kind: .handWound, at: summer, seed: 21)
        w.mainspring = 1
        let mean: (Double) -> Double = { start in
            stride(from: start, to: start + 24 * self.h, by: self.h).map { w.rateBreakdown(at: $0, context: self.ctx) }
                .map { $0.raw - $0.positional }.reduce(0, +) / 24
        }
        w.regulator = -mean(summer)
        XCTAssertEqual(mean(summer), 0, accuracy: 1e-9)
        XCTAssertGreaterThan(mean(winter), 4, "冬は冷えて進む(−0.3秒/日/℃ × 約16℃)")
    }

    // MARK: 機械式

    func testHandWoundStopsAfterPowerReserveAndThenFreezes() {
        var w = Watch(kind: .handWound, at: t0, seed: 1)
        w.mainspring = 1
        w.advance(to: t0 + 41 * h, context: ctx)
        XCTAssertTrue(w.condition.isRunning)
        w.advance(to: t0 + 43 * h, context: ctx)
        XCTAssertEqual(w.condition, .unwound)
        XCTAssertTrue(w.log.contains { $0.kind == .lowPower })
        XCTAssertTrue(w.log.contains { $0.kind == .stopped })
        let frozen = w.displayedTime
        w.advance(to: t0 + 50 * h, context: ctx)
        XCTAssertEqual(w.displayedTime, frozen, "止まった時計の針は動かない")
        // 止まってから4時間後には4時間以上遅れている(文字盤は12時間で一周するので±6時間以内で確認)
        XCTAssertLessThan(w.deviation(at: t0 + 47 * h), -4 * h)
    }

    func testCrownWindingRestartsAndSlipsWhenFull() {
        var w = Watch(kind: .handWound, at: t0, seed: 2)
        w.mainspring = 0
        w.advance(to: t0 + 1, context: ctx)
        XCTAssertEqual(w.condition, .unwound)
        XCTAssertEqual(w.windByCrown(clicks: 30, at: t0 + 2), .wound)
        XCTAssertEqual(w.mainspring, 0.25, accuracy: 1e-9)
        XCTAssertTrue(w.condition.isRunning)
        XCTAssertEqual(w.windByCrown(clicks: 200, at: t0 + 3), .wound)
        XCTAssertEqual(w.windByCrown(at: t0 + 4), .slipping)
        // 続けて巻いた分は1件の記録にまとまる
        XCTAssertEqual(w.log.filter { $0.kind == .crownWound }.count, 1)
        XCTAssertEqual(w.log.last?.kind, .fullyWound)
    }

    func testAutomaticWindsFromSteps() {
        var w = Watch(kind: .automatic, at: t0, seed: 3)
        w.mainspring = 0.1
        // 1時間で6000歩(100歩/分)歩く
        let walk = StepSample(start: t0, end: t0 + h, steps: 6_000)
        w.advance(to: t0 + h, context: ctx, steps: [walk])
        XCTAssertEqual(w.mainspring, 1, accuracy: 0.03)
        XCTAssertTrue(w.isWorn(at: t0 + h))
        XCTAssertEqual(w.temperature(at: t0 + h, context: ctx), Calibration.wristTemperature)
        XCTAssertTrue(w.log.contains { $0.kind == .autoWound })

        // 歩かなければ手巻きと同じくほどけていく
        w.advance(to: t0 + 45 * h, context: ctx)
        XCTAssertEqual(w.condition, .unwound)
    }

    func testSlowWalkingWindsLessThanRunning() {
        var slow = Watch(kind: .automatic, at: t0, seed: 4)
        var fast = Watch(kind: .automatic, at: t0, seed: 4)
        slow.mainspring = 0
        fast.mainspring = 0
        slow.absorbSteps(1_000, cadence: 40, at: t0)
        fast.absorbSteps(1_000, cadence: 160, at: t0)
        XCTAssertLessThan(slow.mainspring, fast.mainspring)
    }

    func testHandWoundIgnoresSteps() {
        var w = Watch(kind: .handWound, at: t0, seed: 5)
        let before = w.mainspring
        w.absorbSteps(5_000, cadence: 100, at: t0)
        XCTAssertEqual(w.mainspring, before)
    }

    // MARK: 時刻合わせ

    func testCrownPullStopsTimeAndSettingIsLogged() {
        var w = Watch(kind: .handWound, at: t0, seed: 6)
        w.pullCrown(at: t0)
        XCTAssertEqual(w.condition, .settingTime)
        w.advance(to: t0 + 30, context: ctx)
        XCTAssertEqual(w.deviation(at: t0 + 30), -30, accuracy: 1e-6, "ハック中は針が止まる")
        XCTAssertEqual(w.windByCrown(at: t0 + 30), .unavailable)
        w.turnHands(by: 30)
        w.pushCrown(at: t0 + 30)
        XCTAssertEqual(w.deviation(at: t0 + 30), 0, accuracy: 1e-6)
        let set = w.log.last!
        XCTAssertEqual(set.kind, .timeSet)
        XCTAssertEqual(set.from!, 0, accuracy: 1e-6, "引き出した時点のずれ")
        XCTAssertEqual(set.to!, 0, accuracy: 1e-6)
    }

    // MARK: クオーツ

    func testQuartzIsAccurateUntilBatteryFades() {
        var w = Watch(kind: .quartz, at: t0, seed: 7)
        w.insertBattery(at: t0) // 既に入っているので何もしない
        XCTAssertEqual(w.battery?.used, 0.6)
        w.advance(to: t0 + 24 * h, context: ctx)
        XCTAssertLessThan(abs(w.deviation(at: t0 + 24 * h)), 3, "電圧が十分なら1日数秒以内")
        // 寿命の残りを使い切る
        w.advance(to: t0 + 3 * 24 * h, context: ctx)
        XCTAssertEqual(w.condition, .batteryDead)
        for kind in [EventKind.endOfLife, .skipping, .stopped] {
            XCTAssertTrue(w.log.contains { $0.kind == kind }, "\(kind) が記録される")
        }
        let stop = w.log.first { $0.kind == .stopped }!
        XCTAssertLessThan(stop.deviation, -60, "止まる前に取りこぼしで大きく遅れる")
    }

    func testQuartzSkippingLosesStepsOneByOne() {
        var w = Watch(kind: .quartz, at: t0, seed: 8)
        w.batteryLife = 1e12 // 実質的に電圧を固定
        w.removeBattery(at: t0)
        w.insertBattery(at: t0)
        // 電圧 ~2.18V(取りこぼし確率 ~50%)の状態を作る
        w = withBattery(w, used: 0.98)
        XCTAssertEqual(w.condition, .skipping)
        var t = t0
        for _ in 0..<600 {
            t += 0.25
            w.advance(to: t, context: ctx)
        }
        let lost = -w.deviation(at: t)
        XCTAssertGreaterThan(lost, 40)
        XCTAssertLessThan(lost, 110)
        XCTAssertEqual(lost, lost.rounded(), accuracy: 0.01, "失うのは1秒単位")
        XCTAssertEqual(w.handAngles().second.truncatingRemainder(dividingBy: 12), 0, "2秒運針")
    }

    func testBatteryRemovalStopsAndReplacementRestarts() {
        var w = Watch(kind: .quartz, at: t0, seed: 9)
        w.removeBattery(at: t0)
        XCTAssertEqual(w.condition, .noBattery)
        w.advance(to: t0 + 120, context: ctx)
        w.insertBattery(at: t0 + 120)
        XCTAssertEqual(w.voltage!, 3.10, accuracy: 1e-9)
        XCTAssertEqual(w.condition, .running)
        XCTAssertEqual(w.deviation(at: t0 + 120), -120, accuracy: 1e-6, "外していた間の分だけ遅れる")
        XCTAssertEqual(w.log.suffix(2).map(\.kind), [.batteryRemoved, .batteryInserted])
    }

    // MARK: 表示と記録

    func testHandAnglesQuantization() {
        var mech = Watch(kind: .handWound, at: t0, seed: 10)
        mech.displayedTime = 1_765_000_000 + 0.2 // 東京で 14:46:40.2
        let a = mech.handAngles(timeZone: ctx.timeZone)
        XCTAssertEqual(a.second, 40.125 * 6, accuracy: 1e-9, "1秒8ビート")
        XCTAssertEqual(a.minute, (46 + 40.125 / 60) * 6, accuracy: 1e-9)
        var quartz = Watch(kind: .quartz, at: t0, seed: 10)
        quartz.displayedTime = mech.displayedTime
        XCTAssertEqual(quartz.handAngles(timeZone: ctx.timeZone).second, 240)
    }

    func testDeviationWrapsToTwelveHourDial() {
        XCTAssertEqual(Watch.wrap(12 * h + 5), 5, accuracy: 1e-9)
        XCTAssertEqual(Watch.wrap(-7 * h), 5 * h, accuracy: 1e-9)
    }

    func testLongCatchUpIsBoundedAndDeterministic() {
        var a = Watch(kind: .automatic, at: t0, seed: 11)
        var b = a
        let steps = (0..<24).map { StepSample(start: t0 + Double($0) * h, end: t0 + Double($0) * h + 600, steps: 300) }
        a.advance(to: t0 + 30 * 24 * h, context: ctx, steps: steps)
        b.advance(to: t0 + 30 * 24 * h, context: ctx, steps: steps)
        XCTAssertEqual(a, b)
        XCTAssertLessThanOrEqual(a.history.count, Calibration.historyLimit)
        XCTAssertEqual(a.lastUpdate, t0 + 30 * 24 * h)
    }

    func testCodableRoundTrip() throws {
        var w = Watch(kind: .quartz, at: t0, seed: 12)
        w.advance(to: t0 + h, context: ctx)
        let data = try JSONEncoder().encode(w)
        let back = try JSONDecoder().decode(Watch.self, from: data)
        XCTAssertEqual(w, back)
    }

    func testExaggerationScalesRate() {
        let w = Watch(kind: .handWound, at: t0, seed: 13)
        let r1 = w.rateBreakdown(at: t0, context: ctx).total
        let r10 = w.rateBreakdown(at: t0, context: SimulationContext(exaggeration: 10, timeZone: ctx.timeZone)).total
        XCTAssertEqual(r10, r1 * 10, accuracy: 1e-9)
    }

    // テスト用: 電池の消費量を直接設定する
    private func withBattery(_ w: Watch, used: Double) -> Watch {
        var json = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(w)) as! [String: Any]
        json["battery"] = ["used": used]
        json["condition"] = "skipping"
        return try! JSONDecoder().decode(Watch.self, from: JSONSerialization.data(withJSONObject: json))
    }
}
