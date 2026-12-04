import SwiftUI
import SwiftData
import UIKit

@main
struct DeafCommApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let container = SecureStore.makeContainer()

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     shouldAllowExtensionPointIdentifier extensionPointIdentifier: UIApplication.ExtensionPointIdentifier) -> Bool {
        extensionPointIdentifier != .keyboard
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.historyDays) private var historyDays = 0

    var body: some View {
        ZStack {
            ConversationView()
            if scenePhase == .background {
                PrivacyCover()
            }
        }
        .task {
            PhraseStore.seedIfNeeded(context)
            SecureStore.purgeOldEntries(context, days: historyDays)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                SecureStore.purgeOldEntries(context, days: historyDays)
            }
        }
    }
}

struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            Image(systemName: "lock.fill")
                .font(.system(size: 80))
                .foregroundStyle(.secondary)
        }
    }
}
