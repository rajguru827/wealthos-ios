import GoogleSignIn
import SwiftUI

@main
struct WealthIOSApp: App {
    @State private var auth = AuthStore()
    @State private var network = NetworkMonitor()
    @State private var appearance = AppearanceStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(auth)
                .environment(network)
                .environment(appearance)
                .preferredColorScheme(appearance.selection.colorScheme)
                .task {
                    await auth.bootstrap()
                }
                .onOpenURL { url in
                    GIDSignIn.sharedInstance.handle(url)
                }
        }
    }
}
