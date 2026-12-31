import SwiftUI

private enum TransactionFormRoute: Identifiable {
    case create
    case edit(Transaction)

    var id: String {
        switch self {
        case .create:
            return "create"
        case .edit(let transaction):
            return "edit-\(transaction.id)"
        }
    }
}

struct TransactionsView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(NetworkMonitor.self) private var network
    @State private var model = TransactionsViewModel()
    @State private var formRoute: TransactionFormRoute?

    var body: some View {
        @Bindable var model = model

        NavigationStack {
            Group {
                if model.isLoading && model.transactions.isEmpty {
                    ScrollView {
                        LoadingStateView(
                            title: "Loading transactions…",
                            message: "Fetching your latest activity."
                        )
                        .cardStyle()
                        .padding(20)
                    }
                    .background(LiquidBackground())
                } else if model.transactions.isEmpty {
                    emptyContent
                } else {
                    listContent
                }
            }
            .navigationTitle("Transactions")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Type", selection: $model.filter) {
                            ForEach(TransactionFilter.allCases) { filter in
                                Text(filter.label).tag(filter)
                            }
                        }
                    } label: {
                        Image(systemName: filterIcon)
                    }
                    .accessibilityLabel("Filter transactions")
                    .accessibilityValue(model.filter.label)
                    .accessibilityHint("Choose transaction type")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        formRoute = .create
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add transaction")
                }
            }
            .task(id: model.filter) {
                await model.load(using: auth.api)
            }
            .sheet(item: $formRoute) { route in
                switch route {
                case .create:
                    AddTransactionView {
                        reload()
                    }
                case .edit(let transaction):
                    AddTransactionView(transaction: transaction) {
                        reload()
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .accountsChanged)) { _ in
                reload()
            }
            .onReceive(NotificationCenter.default.publisher(for: .categoriesChanged)) { _ in
                model.invalidateCategories()
                reload()
            }
            .onChange(of: model.errorMessage) { _, message in
                guard let message else { return }
                AccessibilityNotification.Announcement(message).post()
            }
            .onChange(of: network.isConnected) { _, connected in
                if connected, model.errorMessage != nil {
                    reload()
                }
            }
        }
    }

    private var isOffline: Bool {
        !network.isConnected
    }

    private func reload() {
        Task { await model.load(using: auth.api) }
    }

    @ViewBuilder
    private var emptyContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let error = model.errorMessage {
                    if isOffline {
                        OfflineStateView(
                            message: "Connect to the internet to load your transactions.",
                            onRetry: reload
                        )
                        .cardStyle()
                    } else {
                        StatusStateView(
                            systemImage: "exclamationmark.triangle",
                            title: "Couldn't load transactions",
                            message: error,
                            actionTitle: "Try again",
                            action: reload
                        )
                        .cardStyle()
                    }
                } else {
                    EmptyStateView(
                        systemImage: model.filter == .all ? "list.bullet.rectangle" : "line.3.horizontal.decrease.circle",
                        title: emptyTitle,
                        message: emptyMessage
                    )
                    .cardStyle()

                    if model.filter == .all {
                        Button {
                            formRoute = .create
                        } label: {
                            Label("Add transaction", systemImage: "plus")
                                .frame(maxWidth: .infinity)
                        }
                        .liquidProminentButton()
                        .accessibilityLabel("Add transaction")
                    } else {
                        Button {
                            model.filter = .all
                        } label: {
                            Label("Show all transactions", systemImage: "line.3.horizontal.decrease.circle")
                                .frame(maxWidth: .infinity)
                        }
                        .liquidProminentButton()
                        .accessibilityLabel("Show all transactions")
                    }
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

    private var listContent: some View {
        List {
            if isOffline {
                Section {
                    OfflineBanner(
                        message: "You're offline. Showing the last loaded transactions.",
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

            ForEach(model.groupedSections) { section in
                Section(DateDisplay.dayHeader(section.day)) {
                    ForEach(section.items) { transaction in
                        Button {
                            formRoute = .edit(transaction)
                        } label: {
                            TransactionRow(
                                transaction: transaction,
                                categoryEmoji: model.categoryEmoji(for: transaction.category?.id)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Edit transaction. Swipe left to delete.")
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    Task {
                                        await model.delete(transaction, using: auth.api)
                                    }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .accessibilityAction(named: "Delete") {
                                Task {
                                    await model.delete(transaction, using: auth.api)
                                }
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

    private var filterIcon: String {
        model.filter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill"
    }

    private var emptyTitle: String {
        model.filter == .all ? "No transactions" : "No \(model.filter.label.lowercased()) transactions"
    }

    private var emptyMessage: String {
        if model.filter != .all {
            return "No \(model.filter.label.lowercased()) transactions found. Try another filter."
        }
        return "Add your first transaction or pull to refresh."
    }
}

private struct TransactionRow: View {
    let transaction: Transaction
    let categoryEmoji: String?

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(iconColor.opacity(0.14))
                    .frame(width: 40, height: 40)
                if let iconEmoji {
                    Text(iconEmoji)
                        .font(.system(size: 20))
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: iconName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(iconColor)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text(MoneyFormatter.transactionAmount(transaction))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(amountColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(subtitle)")
        .accessibilityValue(accessibilityAmount)
        .accessibilityHint("Tap to edit. Swipe left to delete.")
    }

    private var accessibilityAmount: String {
        "\(transaction.type.label), \(MoneyFormatter.currency(transaction.amount))"
    }

    private var title: String {
        if let description = transaction.description?.trimmedNilIfEmpty {
            return description
        }
        if let category = transaction.category {
            return category.name
        }
        return transaction.type.label
    }

    private var subtitle: String {
        var parts: [String]
        if transaction.type == .transfer, let toAccount = transaction.toAccount {
            parts = ["\(transaction.account.name) → \(toAccount.name)"]
        } else {
            parts = [transaction.account.name]
            if let category = transaction.category, transaction.description?.trimmedNilIfEmpty != nil {
                parts.append(category.name)
            }
        }
        if let subCategory = transaction.subCategory?.trimmedNilIfEmpty {
            parts.append(subCategory)
        }
        return parts.joined(separator: " · ")
    }

    private var iconName: String {
        switch transaction.type {
        case .income:
            return "arrow.down.left"
        case .expense:
            return transaction.category != nil ? "tag.fill" : "arrow.up.right"
        case .transfer:
            return "arrow.left.arrow.right"
        }
    }

    private var iconEmoji: String? {
        guard transaction.category != nil else { return nil }
        return transaction.category?.icon?.trimmedNilIfEmpty ??
            categoryEmoji ??
            transaction.type.defaultCategoryEmoji
    }

    private var iconColor: Color {
        if let categoryColor = transaction.category?.color?.trimmedNilIfEmpty {
            return Color(hex: categoryColor, fallback: transaction.type.defaultCategoryHex)
        }
        switch transaction.type {
        case .income:
            return .green
        case .expense:
            return .orange
        case .transfer:
            return .blue
        }
    }

    private var amountColor: Color {
        switch transaction.type {
        case .income:
            return .green
        case .expense:
            return .primary
        case .transfer:
            return .secondary
        }
    }
}
