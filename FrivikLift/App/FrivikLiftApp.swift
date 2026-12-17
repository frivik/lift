import SwiftUI
import SwiftData

@main
struct FrivikLiftApp: App {
    private let container: ModelContainer
    @State private var appState: AppState

    init() {
        let schema = Schema(FrivikLiftSchema.models)
        // `.automatic` syncs through iCloud when the app is built with the iCloud
        // (CloudKit) capability, and keeps a local store on this device otherwise.
        let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
        do {
            container = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Failed to open the Frivik Lift database: \(error)")
        }
        let context = container.mainContext
        ExerciseSeeder.seed(into: context)
        #if DEBUG
        DemoData.seedIfRequested(into: context)
        #endif
        BodyWeightStore.refresh(from: context)
        // A rest timer can't survive the app being closed; clear any leftover Live Activity.
        RestLiveActivity.endAll()
        let appState = AppState()
        _appState = State(initialValue: appState)
        // Start listening to the Apple Watch now: the watch can wake this app in the
        // background, before any window exists.
        WatchBridge.shared.start(container: container, appState: appState)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .tint(Theme.accent)
        }
        .modelContainer(container)
    }
}
