import SwiftUI
import WidgetKit

@main
struct SleepCycleAlarmApp: App {
    @StateObject private var store = SleepStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .task {
                    store.syncActiveAlarmState()
                    store.startObservingSystemAlarms()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        store.syncActiveAlarmState()
                    }
                }
                .onOpenURL { url in
                    guard url.scheme == "sleepcyclealarm", url.host == "sleep-now" else { return }
                    Task {
                        _ = try? await store.activateSleepAlarm(now: Date())
                        WidgetCenter.shared.reloadAllTimelines()
                    }
                }
        }
    }
}
