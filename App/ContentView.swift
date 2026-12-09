import HandfulClockCore
import SwiftUI

struct ContentView: View {
    @Environment(ClockStore.self) private var store
    @State private var confirmReplace = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var store = store
        let watch = store.watch
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("時計", selection: $store.selected) {
                    ForEach(MovementKind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)

                WatchFaceView()
                    .padding(.vertical, 4)

                statusCard(watch)
                maintenanceCard(watch)
                rateCard(watch)
                settingsCard(watch)
                logCard(watch)

                Button("この時計を新品に交換する", role: .destructive) { confirmReplace = true }
                    .frame(maxWidth: .infinity)
                    .confirmationDialog("記録とずれを捨てて、時刻の合った新品にしますか？",
                                        isPresented: $confirmReplace, titleVisibility: .visible) {
                        Button("新品に交換", role: .destructive) { store.replaceWatch() }
                    }
            }
            .padding()
        }
        .background(DialPalette.surface(colorScheme))
    }

    // MARK: 状態

    private func statusCard(_ w: Watch) -> some View {
        Card {
            Label(w.condition.label, systemImage: w.condition.isWarning ? "exclamationmark.triangle.fill" : "checkmark.circle")
                .foregroundStyle(w.condition.isWarning ? .orange : .secondary)
                .font(.subheadline.weight(.medium))
            if store.reveal {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Fmt.deviation(w.deviation(at: store.now)))
                        .font(.system(size: 40, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text("正しい時刻とのずれ").font(.footnote).foregroundStyle(.secondary)
                }
                HStack {
                    Text("正しい時刻 \(Fmt.time(store.now))")
                    Spacer()
                    Text("この時計 \(Fmt.time(w.displayedTime))")
                }
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
            } else {
                Text("答え合わせはオフ。ほかの時計や時報と見比べてください。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Divider()
            if w.kind.isMechanical {
                Meter(title: "ゼンマイ", value: w.mainspring,
                      detail: "残り \(Fmt.hours(w.powerReserveRemaining ?? 0)) · 振り角 \(Int(w.amplitude ?? 0))°",
                      warn: w.mainspring < Calibration.lowPowerThreshold)
            } else if let v = w.voltage, let b = w.battery {
                Meter(title: "電池", value: 1 - b.used, detail: Fmt.volts(v), warn: v < Calibration.endOfLifeVoltage)
            } else {
                Text("電池が入っていません").font(.subheadline).foregroundStyle(.orange)
            }
            if w.kind == .automatic {
                HStack {
                    Label("今日 \(Int(store.stepsToday)) 歩", systemImage: "figure.walk")
                    Spacer()
                    Text(w.isWorn(at: store.now) ? "腕に着けている(\(Int(Calibration.wristTemperature))℃)" : "置いてある")
                }
                .font(.footnote).foregroundStyle(.secondary)
                if store.pedometerDenied {
                    Text("モーションとフィットネスへのアクセスが許可されていないため、歩いても巻き上がりません。設定アプリから許可してください。")
                        .font(.footnote).foregroundStyle(.orange)
                }
            }
        }
    }

    // MARK: 手入れ

    private func maintenanceCard(_ w: Watch) -> some View {
        Card {
            Text("手入れ").font(.headline)
            if w.kind.isMechanical {
                Button {
                    store.windCrown()
                } label: {
                    Label("竜頭を巻く(長押しで巻き続ける)", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .buttonRepeatBehavior(.enabled)
                .disabled(w.crownPulled)
            } else if w.battery == nil {
                Button { store.insertBattery() } label: {
                    Label("新しい電池を入れる", systemImage: "battery.100").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button { store.removeBattery() } label: {
                    Label("裏蓋を開けて電池を外す", systemImage: "battery.0").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            Button { store.toggleCrown() } label: {
                Label(w.crownPulled ? "竜頭を押し込んで動かす" : "竜頭を引いて時刻を合わせる",
                      systemImage: w.crownPulled ? "arrow.right.to.line" : "arrow.left.to.line")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            if w.crownPulled {
                HStack {
                    ForEach([-60.0, -10, 10, 60], id: \.self) { s in
                        Button(s.magnitude >= 60 ? (s < 0 ? "−1分" : "+1分") : (s < 0 ? "−10秒" : "+10秒")) {
                            store.turnHands(by: s)
                            Haptics.handDetent()
                        }
                        .buttonStyle(.bordered)
                        .buttonRepeatBehavior(.enabled)
                        .frame(maxWidth: .infinity)
                    }
                }
                Text("文字盤をなぞるか竜頭を上下にドラッグすると針が回ります。秒針は止まっているので、正しい時刻の0秒に合わせて押し込みましょう。")
                    .font(.footnote).foregroundStyle(.secondary)
            } else if w.kind.isMechanical {
                Text("文字盤の右の竜頭を上へドラッグしても巻けます。タップで引き出し。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: 歩度

    private func rateCard(_ w: Watch) -> some View {
        let r = w.rateBreakdown(at: store.now, context: store.context)
        let x = r.exaggeration
        let rows: [(String, Double)] = [
            (w.kind.isMechanical ? "振り角(ゼンマイの力)" : "電圧", r.primary * x),
            (String(format: "温度 %.0f℃(%@)", r.celsius, Fmt.season(store.now)), r.temperature * x),
            (w.kind.isMechanical ? "姿勢差・ゆらぎ" : "ゆらぎ", r.positional * x),
            ("個体差", r.individual * x),
            (w.kind.isMechanical ? "緩急針" : "トリマー", r.regulator * x),
        ]
        let scale = max(1, rows.map { abs($0.1) }.max() ?? 1)
        return Card {
            HStack {
                Text("いまの歩度").font(.headline)
                Spacer()
                Text(w.condition.isRunning ? Fmt.rate(r.total) : "停止中")
                    .font(.headline.monospacedDigit())
            }
            ForEach(rows.indices, id: \.self) { i in
                let (name, value) = rows[i]
                HStack(spacing: 8) {
                    Text(name).font(.footnote).frame(width: 130, alignment: .leading)
                    DivergingBar(value: value / scale)
                    Text(Fmt.rate(value)).font(.footnote.monospacedDigit()).frame(width: 90, alignment: .trailing)
                }
            }
            if x != 1 {
                Text("誇張 ×\(Int(x)) を掛けた値です。").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: 設定

    private func settingsCard(_ w: Watch) -> some View {
        @Bindable var store = store
        let range: ClosedRange<Double> = w.kind.isMechanical ? -15...15 : -2...2
        return Card {
            Text("設定").font(.headline)
            Toggle("答え合わせを表示", isOn: $store.reveal)
            Picker("ずれの誇張", selection: $store.exaggeration) {
                Text("×1 実機並み").tag(1.0)
                Text("×10").tag(10.0)
                Text("×100").tag(100.0)
            }
            VStack(alignment: .leading) {
                HStack {
                    Text(w.kind.isMechanical ? "緩急針" : "トリマー")
                    Spacer()
                    Text(Fmt.rate(w.regulator)).monospacedDigit().foregroundStyle(.secondary)
                }
                Slider(value: Binding(get: { w.regulator }, set: { store.setRegulator($0) }),
                       in: range, step: w.kind.isMechanical ? 0.5 : 0.1)
                Text("個体差は \(Fmt.rate(w.individualOffset))(誇張前)。逆向きに合わせると正確になります。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if w.kind == .quartz {
                Picker("電池の寿命", selection: Binding(get: { w.batteryLife }, set: { store.setBatteryLife($0) })) {
                    Text("1時間(テスト用)").tag(3_600.0)
                    Text("1日").tag(86_400.0)
                    Text("1週間").tag(7 * 86_400.0)
                    Text("1か月").tag(30 * 86_400.0)
                    Text("2年(実機並み)").tag(730 * 86_400.0)
                }
            }
        }
    }

    // MARK: 記録

    private func logCard(_ w: Watch) -> some View {
        Card {
            Text("記録").font(.headline)
            ForEach(Array(w.log.suffix(20).reversed().enumerated()), id: \.offset) { _, e in
                HStack(alignment: .firstTextBaseline) {
                    Text(Fmt.stamp(e.time)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        .frame(width: 80, alignment: .leading)
                    Text(e.label).font(.footnote)
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

// MARK: - 部品

struct Card<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DialPalette.card(colorScheme), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct Meter: View {
    var title: String
    var value: Double
    var detail: String
    var warn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
                Text("\(Fmt.percent(value)) · \(detail)").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            }
            ProgressView(value: min(1, max(0, value)))
                .tint(warn ? .red : .primary)
        }
    }
}

/// 中央から左右に伸びる棒(右 = 進み、左 = 遅れ)。value は −1…1。
struct DivergingBar: View {
    var value: Double

    var body: some View {
        GeometryReader { geo in
            let half = geo.size.width / 2
            let w = half * min(1, abs(value))
            ZStack(alignment: .leading) {
                Rectangle().fill(.quaternary).frame(width: 1).offset(x: half)
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.primary.opacity(0.55))
                    .frame(width: max(1, w), height: 8)
                    .offset(x: value >= 0 ? half : half - w)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 14)
    }
}
