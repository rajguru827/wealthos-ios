import PopupView
import SwiftUI

struct AccountsView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(NetworkMonitor.self) private var network
    @State private var model = AccountsViewModel()
    @State private var formRoute: AccountFormRoute?
    @State private var accountToDelete: Account?
    @State private var deleteError: String?
    @State private var toast: ToastMessage?

    var body: some View {
        NavigationStack {
            Group {
                if model.isLoading && model.accounts.isEmpty {
                    ScrollView {
                        LoadingStateView(
                            title: "Loading accounts…",
                            message: "Fetching balances and account details."
                        )
                        .cardStyle()
                        .padding(20)
                    }
                    .background(LiquidBackground())
                } else if model.accounts.isEmpty {
                    emptyContent
                } else {
                    accountsList
                }
            }
            .navigationTitle("Accounts")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        CategoriesView()
                    } label: {
                        Image(systemName: "tag")
                    }
                    .accessibilityLabel("Categories")
                    .accessibilityHint("Manage income and expense categories")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        formRoute = .create
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add account")
                }
            }
            .task {
                await model.load(using: auth.api)
            }
            .sheet(item: $formRoute) { route in
                AccountFormView(route: route) { saved in
                    model.upsert(saved)
                    let message: String
                    if case .create = route {
                        message = "Account added"
                    } else {
                        message = "Account updated"
                    }
                    toast = ToastMessage(message: message, style: .success)
                }
            }
            .confirmationDialog(
                "Delete account?",
                isPresented: deleteDialogPresented,
                titleVisibility: .visible,
                presenting: accountToDelete
            ) { account in
                Button("Delete \(account.name)", role: .destructive) {
                    Task { await delete(account) }
                }
                Button("Cancel", role: .cancel) {
                    accountToDelete = nil
                }
            } message: { account in
                Text("Deleting \(account.name) also deletes all of its transactions. This can't be undone.")
            }
            .alert(
                "Couldn't delete account",
                isPresented: deleteErrorPresented
            ) {
                Button("OK", role: .cancel) {
                    deleteError = nil
                }
            } message: {
                Text(deleteError ?? "")
            }
            .onChange(of: model.errorMessage) { _, message in
                guard let message else { return }
                AccessibilityNotification.Announcement(message).post()
            }
            .onReceive(NotificationCenter.default.publisher(for: .transactionsChanged)) { _ in
                reload()
            }
            .onChange(of: toast) { _, value in
                guard let value else { return }
                AccessibilityNotification.Announcement(value.message).post()
            }
            .onChange(of: network.isConnected) { _, connected in
                if connected, model.errorMessage != nil {
                    reload()
                }
            }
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
        }
    }

    private var isOffline: Bool {
        !network.isConnected
    }

    private var deleteDialogPresented: Binding<Bool> {
        Binding(
            get: { accountToDelete != nil },
            set: { presented in
                if !presented { accountToDelete = nil }
            }
        )
    }

    private var deleteErrorPresented: Binding<Bool> {
        Binding(
            get: { deleteError != nil },
            set: { presented in
                if !presented { deleteError = nil }
            }
        )
    }

    private func reload() {
        Task { await model.load(using: auth.api) }
    }

    private func delete(_ account: Account) async {
        accountToDelete = nil
        do {
            try await model.delete(account, using: auth.api)
            toast = ToastMessage(message: "\(account.name) deleted", style: .info)
        } catch {
            deleteError = error.localizedDescription
        }
    }

    @ViewBuilder
    private var emptyContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let error = model.errorMessage {
                    if isOffline {
                        OfflineStateView(
                            message: "Connect to the internet to load your accounts.",
                            onRetry: reload
                        )
                        .cardStyle()
                    } else {
                        StatusStateView(
                            systemImage: "exclamationmark.triangle",
                            title: "Couldn't load accounts",
                            message: error,
                            actionTitle: "Try again",
                            action: reload
                        )
                        .cardStyle()
                    }
                } else {
                    EmptyStateView(
                        systemImage: "building.columns",
                        title: "No accounts yet",
                        message: "Add a bank account, card, wallet or cash balance to start tracking your money."
                    )
                    .cardStyle()

                    Button {
                        formRoute = .create
                    } label: {
                        Label("Add account", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .liquidProminentButton()
                    .accessibilityLabel("Add account")
                }
            }
            .padding(20)
        }
        .background(LiquidBackground())
        .refreshable {
            await auth.api.refreshFromServer {
                await model.load(using: auth.api)
            }
        }
    }

    private var accountsList: some View {
        List {
            if isOffline {
                Section {
                    OfflineBanner(
                        message: "You're offline. Showing the last loaded accounts.",
                        onRetry: reload
                    )
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            } else if let error = model.errorMessage {
                Section {
                    ErrorBanner(message: error, onRetry: reload)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }

            Section {
                summaryCard
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            ForEach(model.groupedAccounts()) { group in
                Section(group.type.pluralLabel) {
                    ForEach(group.accounts) { account in
                        Button {
                            formRoute = .edit(account)
                        } label: {
                            AccountRow(account: account)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                accountToDelete = account
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .accessibilityAction(named: "Delete") {
                            accountToDelete = account
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(LiquidBackground())
        .refreshable {
            await auth.api.refreshFromServer {
                await model.load(using: auth.api)
            }
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Total balance")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.82))
                Spacer()
                Image(systemName: "building.columns.fill")
                    .foregroundStyle(.white.opacity(0.65))
                    .accessibilityHidden(true)
            }

            Text(MoneyFormatter.currency(model.totalBalance))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            HStack(spacing: 8) {
                summaryPill(
                    icon: "wallet.pass",
                    text: "\(model.accounts.count) account\(model.accounts.count == 1 ? "" : "s")"
                )
                if model.creditOwed > 0 {
                    summaryPill(
                        icon: "creditcard",
                        text: "\(MoneyFormatter.currency(model.creditOwed)) owed"
                    )
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [.indigo, Color(red: 0.24, green: 0.2, blue: 0.62)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [.white.opacity(0.22), .clear],
                        startPoint: .topLeading,
                        endPoint: .center
                    )
                )
                .allowsHitTesting(false)
        )
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).liquidSpecularStroke())
        .shadow(color: .indigo.opacity(0.30), radius: 18, y: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Total balance")
        .accessibilityValue(summaryAccessibilityValue)
    }

    private var summaryAccessibilityValue: String {
        var parts = [
            MoneyFormatter.currency(model.totalBalance),
            "\(model.accounts.count) account\(model.accounts.count == 1 ? "" : "s")"
        ]
        if model.creditOwed > 0 {
            parts.append("\(MoneyFormatter.currency(model.creditOwed)) owed on credit cards")
        }
        return parts.joined(separator: ", ")
    }

    private func summaryPill(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption2.weight(.semibold))
                .accessibilityHidden(true)
            Text(text)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.white.opacity(0.18), in: Capsule())
    }
}

private struct AccountRow: View {
    let account: Account

    var body: some View {
        let type = account.accountType
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(type.tint.opacity(0.14))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).liquidSpecularStroke(lineWidth: 0.8))
                    .frame(width: 42, height: 42)
                Image(systemName: type.systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(type.tint)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(account.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if !account.isEnabled {
                        Text("Inactive")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.14), in: Capsule())
                    }
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(MoneyFormatter.currency(account.balance))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(account.balance < 0 ? Color.red : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(type.label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(account.name)
        .accessibilityValue(accessibilityValue(type: type))
        .accessibilityHint("Edit account")
    }

    private var subtitle: String {
        var parts: [String] = []
        if let bank = account.bank?.trimmedNilIfEmpty {
            parts.append(bank)
        }
        if let mask = account.mask?.trimmedNilIfEmpty {
            parts.append("••••\(mask)")
        }
        if let role = account.role?.trimmedNilIfEmpty {
            parts.append(role.capitalized)
        }
        return parts.isEmpty ? "No bank details" : parts.joined(separator: " · ")
    }

    private func accessibilityValue(type: AccountType) -> String {
        var parts = [
            type.label,
            "balance \(MoneyFormatter.currency(account.balance))"
        ]
        if !account.isEnabled {
            parts.append("inactive")
        }
        if let bank = account.bank?.trimmedNilIfEmpty {
            parts.append(bank)
        }
        if let mask = account.mask?.trimmedNilIfEmpty {
            parts.append("ending \(mask)")
        }
        if let role = account.role?.trimmedNilIfEmpty {
            parts.append(role)
        }
        return parts.joined(separator: ", ")
    }
}
