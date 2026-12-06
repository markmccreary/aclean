import SwiftUI

@main
struct RollCallApp: App {
    @State private var library = LibraryModel()
    @State private var store = DecisionStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .environment(store)
                #if DEBUG
                // Screenshot hook for CI: `-rcDark YES` forces dark mode.
                .preferredColorScheme(UserDefaults.standard.bool(forKey: "rcDark") ? .dark : nil)
                #endif
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { store.saveNow() }
        }
    }
}

struct RootView: View {
    @Environment(LibraryModel.self) private var library
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch library.status {
            case .authorized, .limited:
                MainTabs()
            case .notDetermined:
                PermissionView(denied: false)
            default:
                PermissionView(denied: true)
            }
        }
        .task { await library.start() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { library.refreshStatus() }
        }
    }
}
