import AppIntents
import HandfulClockCore
import SwiftUI
import WidgetKit

// MARK: - 設定(どの時計を表示するか)

enum WatchChoice: String, AppEnum {
    case selected, handWound, automatic, quartz

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "時計"
    static var caseDisplayRepresentations: [WatchChoice: DisplayRepresentation] = [
        .selected: "アプリで表示中の時計",
        .handWound: "手巻き",
        .automatic: "自動巻き",
        .quartz: "クオーツ",
    ]

    func resolve(_ state: AppState) -> MovementKind {
        switch self {
        case .selected: return state.selected
        case .handWound: return .handWound
        case .automatic: return .automatic
        case .quartz: return .quartz
        }
    }
}

struct SelectWatchIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "時計を選ぶ"
    static var description = IntentDescription("ウィジェットに表示する時計を選びます。")

    @Parameter(title: "時計", default: .selected)
    var watch: WatchChoice
}

// MARK: - タイムライン

struct WatchEntry: TimelineEntry {
    let date: Date
    let kind: MovementKind
    let hands: HandAngles
    let truth: HandAngles?
    let mainspring: Double?
    let voltage: Double?
    let powerReserve: Double?
    let condition: Condition
    let deviation: Double
    /// この時計の表示時刻(1970年からの秒)。
    let displayedTime: Double
    /// この時計の表示時刻が「0:00:00」だった実時刻。Text(timerInterval:) で秒まで動かすのに使う。
    let clockOrigin: Date
}

/// ウィジェットは毎秒は描き直せないので、保存された状態から「誰も触らなかった場合」の
/// 1分ごとの姿を先に計算して並べておく。乱数の状態も保存されているので、
/// 後でアプリを開いたときの計算結果と一致する(歩いた分だけはアプリ側で反映される)。
struct Provider: AppIntentTimelineProvider {
    static let minutesAhead = 120

    func placeholder(in context: Context) -> WatchEntry {
        let t = Date().timeIntervalSince1970
        return Self.entries(state: .fresh(at: t), kind: .automatic, from: t, count: 1)[0]
    }

    func snapshot(for configuration: SelectWatchIntent, in context: Context) async -> WatchEntry {
        let t = Date().timeIntervalSince1970
        let state = SharedStorage.load() ?? .fresh(at: t)
        return Self.entries(state: state, kind: configuration.watch.resolve(state), from: t, count: 1)[0]
    }

    func timeline(for configuration: SelectWatchIntent, in context: Context) async -> Timeline<WatchEntry> {
        let t = Date().timeIntervalSince1970
        let state = SharedStorage.load() ?? .fresh(at: t)
        let entries = Self.entries(state: state, kind: configuration.watch.resolve(state), from: t, count: Self.minutesAhead)
        return Timeline(entries: entries, policy: .atEnd)
    }

    static func entries(state: AppState, kind: MovementKind, from t: Double, count: Int) -> [WatchEntry] {
        guard var w = state.watch(kind) else { return [] }
        let ctx = state.context
        let firstMinute = (t / 60).rounded(.down) * 60
        return (0..<count).map { i in
            let at = i == 0 ? t : firstMinute + Double(i) * 60
            w.advance(to: at, context: ctx)
            let offset = Double(TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: w.displayedTime)))
            var secondsOfDay = (w.displayedTime + offset).truncatingRemainder(dividingBy: 86_400)
            if secondsOfDay < 0 { secondsOfDay += 86_400 }
            return WatchEntry(
                date: Date(timeIntervalSince1970: at),
                kind: kind,
                hands: w.handAngles(),
                truth: state.reveal ? HandAngles.trueTime(at: at) : nil,
                mainspring: kind.isMechanical ? w.mainspring : nil,
                voltage: w.voltage,
                powerReserve: w.powerReserveRemaining,
                condition: w.condition,
                deviation: state.reveal ? w.deviation(at: at) : .nan,
                displayedTime: w.displayedTime,
                clockOrigin: Date(timeIntervalSince1970: at - secondsOfDay)
            )
        }
    }
}

// MARK: - 表示

struct WatchWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchEntry

    var body: some View {
        content
            .widgetURL(URL(string: "handfulclock://watch/\(entry.kind.rawValue)"))
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                DialView(kind: entry.kind, hands: entry.hands, truth: entry.truth, mainspring: entry.mainspring,
                         style: .glyph)
                    .padding(2)
            }
            .containerBackground(for: .widget) { Color.clear }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Image(systemName: entry.condition.isRunning ? "clock" : "exclamationmark.triangle.fill")
                    Text(entry.kind.label)
                }
                .font(.caption2)
                clockText
                    .font(.system(.title2, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                Text(statusLine).font(.caption2).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .containerBackground(for: .widget) { Color.clear }
        case .accessoryInline:
            Label {
                if entry.condition.isRunning { clockText } else { Text("\(entry.kind.label)が止まっている") }
            } icon: {
                Image(systemName: "clock")
            }
            .containerBackground(for: .widget) { Color.clear }
        case .systemMedium:
            HStack(spacing: 14) {
                dial
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.kind.label).font(.caption).foregroundStyle(.secondary)
                    clockText
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.6)
                    if !entry.deviation.isNaN {
                        Text("ずれ \(Fmt.deviation(entry.deviation))").font(.footnote.monospacedDigit())
                    }
                    Label(statusLine, systemImage: entry.condition.isWarning ? "exclamationmark.triangle.fill" : "gauge.medium")
                        .font(.caption)
                        .foregroundStyle(entry.condition.isWarning ? .orange : .secondary)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .containerBackground(for: .widget) { WidgetGround() }
        default:
            dial
                .overlay(alignment: .bottomTrailing) {
                    if entry.condition.isWarning {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.white, .orange)
                            .padding(4)
                            .background(.black.opacity(0.6), in: Circle())
                    }
                }
                .containerBackground(for: .widget) { WidgetGround() }
        }
    }

    private var dial: some View {
        DialView(kind: entry.kind, hands: entry.hands, truth: entry.truth, mainspring: entry.mainspring, style: .widget)
            .aspectRatio(1, contentMode: .fit)
    }

    /// 秒まで動くデジタル表示。止まっている時計は止まった時刻のまま。
    @ViewBuilder private var clockText: some View {
        if entry.condition.isRunning {
            Text(timerInterval: entry.clockOrigin...entry.clockOrigin.addingTimeInterval(2 * 86_400),
                 countsDown: false, showsHours: true)
        } else {
            Text(Fmt.time(entry.displayedTime))
        }
    }

    private var statusLine: String {
        if entry.condition != .running { return entry.condition.shortLabel }
        if let p = entry.powerReserve { return "ゼンマイ残り \(Fmt.hours(p))" }
        if let v = entry.voltage { return "電池 \(Fmt.volts(v))" }
        return entry.condition.shortLabel
    }
}

/// ホーム画面ウィジェットの地の色(ライトは石の灰色、ダークは黒鉛色)。
struct WidgetGround: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        scheme == .dark ? Color(hex: 0x1C1D1F) : Color(hex: 0xE6E3DC)
    }
}

// MARK: - ウィジェット

struct HandfulClockWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "HandfulClockWidget", intent: SelectWatchIntent.self, provider: Provider()) { entry in
            WatchWidgetView(entry: entry)
        }
        .configurationDisplayName("手のかかる時計")
        .description("狂い続ける時計をホーム画面とロック画面に。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct HandfulClockWidgetBundle: WidgetBundle {
    var body: some Widget {
        HandfulClockWidget()
    }
}
