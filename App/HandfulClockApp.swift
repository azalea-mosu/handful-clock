import HandfulClockCore
import SwiftUI

@main
struct HandfulClockApp: App {
    @State private var store = ClockStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                // ウィジェットをタップしたら、その時計を表示する
                .onOpenURL { url in
                    if url.host == "watch", let kind = MovementKind(rawValue: url.lastPathComponent) {
                        store.selected = kind
                    }
                }
                .task(id: scenePhase) {
                    switch scenePhase {
                    case .active: await store.becameActive()
                    case .background: store.enteredBackground()
                    default: break
                    }
                }
        }
    }
}
