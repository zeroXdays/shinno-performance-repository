import SwiftUI

@main
struct ShinnoLightsApp: App {
    @StateObject private var garage = GarageStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            PurchaseGateView {
                ContentView()
                    .environmentObject(garage)
            }
            .preferredColorScheme(.dark)
            .tint(Color(red: 0.88, green: 0.02, blue: 0))
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                garage.persistSettings()
            }
            guard !garage.needsSetup else { return }
            if phase == .active {
                garage.resumeAutoConnect()
                SpeedDriveMonitor.shared.sync(garage: garage)
                DayScheduleMonitor.shared.sync(garage: garage)
            } else {
                SpeedDriveMonitor.shared.continueInBackground(garage: garage)
                DayScheduleMonitor.shared.refresh()
                if garage.settings.autoConnect {
                    garage.restoreConnections()
                }
            }
        }
    }
}
