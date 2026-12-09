import Foundation
import HandfulClockCore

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

    func watch(_ kind: MovementKind) -> Watch? { watches.first { $0.kind == kind } }

    var context: SimulationContext {
        SimulationContext(exaggeration: exaggeration, timeZone: .current)
    }
}

/// アプリとウィジェットが同じ状態ファイルを読むための保存場所(App Group)。
enum SharedStorage {
    /// Info.plist の AppGroupIdentifier(ビルド設定 APP_GROUP_ID から入る)。
    static let appGroup = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String
        ?? "group.com.example.handfulclock"
    private static let fileName = "handful-clock.json"

    /// App Group が使えない環境(署名なしのビルドなど)ではアプリ専用の場所に保存する。
    /// 保存のたびに App Group を問い合わせないよう、一度だけ決める。
    static let fileURL: URL = resolveFileURL()

    private static func resolveFileURL() -> URL {
        if let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) {
            return group.appendingPathComponent(fileName)
        }
        return legacyURL
    }

    /// App Group 導入前の保存場所。
    private static var legacyURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(fileName)
    }

    static func load() -> AppState? {
        let fm = FileManager.default
        // 古い場所にだけファイルがあれば App Group 側へ移す
        if fileURL != legacyURL, !fm.fileExists(atPath: fileURL.path), fm.fileExists(atPath: legacyURL.path) {
            try? fm.moveItem(at: legacyURL, to: fileURL)
        }
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(AppState.self, from: data)
    }

    static func save(_ state: AppState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
