import Combine
import PopupView
import SwiftUI

struct MainTabView: View {
    @State private var selectedIndex = 0
    @State private var toast: ToastMessage?

    var body: some View {
        TabView(selection: $selectedIndex) {
            HomeView()
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }
                .tag(0)

            TransactionsView()
                .tabItem {
                    Label("Transactions", systemImage: "list.bullet.rectangle.fill")
                }
                .tag(1)

            AccountsView()
                .tabItem {
                    Label("Accounts", systemImage: "building.columns.fill")
                }
                .tag(2)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(3)
        }
        .tint(.indigo)
        .popup(item: $toast) { toast in
            ToastBanner(toast: toast)
        } customize: {
            $0
                .type(.floater(verticalPadding: 12, horizontalPadding: 24, useSafeAreaInset: true))
                .position(.top)
                .appearFrom(.topSlide)
                .disappearTo(.topSlide)
                .animation(.spring(response: 0.35, dampingFraction: 0.82))
                .autohideIn(2)
                .closeOnTap(true)
                .dragToDismiss(true)
                .displayMode(.window)
                .becomesKeyWindow(false)
        }
        .onReceive(NotificationCenter.default.publisher(for: .transactionsChanged)) { notification in
            let action = notification.userInfo?["action"] as? String
            if action == "deleted" {
                toast = .deletedTransaction()
            } else if action == "updated" {
                toast = .updatedTransaction()
            } else if notification.object is Transaction {
                toast = .savedTransaction()
            }
        }
        .onChange(of: toast) { _, newValue in
            guard let newValue else { return }
            AccessibilityNotification.Announcement(newValue.message).post()
        }
    }
}
