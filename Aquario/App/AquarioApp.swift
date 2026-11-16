import SwiftUI
import SwiftData

@main struct AquarioApp: App {
    private let startup = Result {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        let testing = arguments.contains("--ui-testing")
        let demo = arguments.contains("--demo-aquariums")
        if testing || demo {
            let store = try TankStore(configuration: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none),
                                      remindersEnabled: false)
            if demo && !testing {
                try store.restore(Backup(tanks: DemoAquariums.tanks()))
            }
            return store
        }
        #endif
        return try TankStore()
    }
    @AppStorage("appearance") private var appearance = Appearance.system
    var body: some Scene {
        WindowGroup {
            switch startup {
            case .success(let store):
                AquariumList().environment(store)
                    .tint(AquaTheme.accent)
                    .environment(\.locale, Locale(identifier: "pt_BR"))
                    .preferredColorScheme(appearance.scheme)
            case .failure(let error):
                ContentUnavailableView("Não foi possível abrir os registros", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text(error.localizedDescription))
            }
        }
    }
}

enum Appearance: String, CaseIterable {
    case system = "Sistema", light = "Claro", dark = "Escuro"
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
