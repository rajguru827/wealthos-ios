import SwiftUI

struct AddTransactionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var auth
    @Environment(NetworkMonitor.self) private var network

    let transaction: Transaction?
    let onSaved: () -> Void

    @State private var accounts: [Account] = []
    @State private var categories: [Category] = []
    @State private var subcategories: [Subcategory] = []
    @State private var isLoadingOptions = true
    @State private var loadError: String?

    @State private var type: TransactionType = .expense
    @State private var amountText = ""
    @State private var accountId = ""
    @State private var toAccountId = ""
    @State private var categoryId = ""
    @State private var subCategory = ""
    @State private var date = Date()
    @State private var description = ""
    @State private var isSaving = false
    @State private var saveError: String?

    init(transaction: Transaction? = nil, onSaved: @escaping () -> Void) {
        self.transaction = transaction
        self.onSaved = onSaved

        guard let transaction else { return }
        _type = State(initialValue: transaction.type)
        _amountText = State(initialValue: Self.amountInput(from: transaction.amount))
        _accountId = State(initialValue: transaction.account.id)
        _toAccountId = State(initialValue: transaction.toAccount?.id ?? "")
        _categoryId = State(initialValue: transaction.category?.id ?? "")
        _subCategory = State(initialValue: transaction.subCategory ?? "")
        _date = State(initialValue: transaction.date)
        _description = State(initialValue: transaction.description ?? "")
    }

    private static func amountInput(from paise: Int) -> String {
        let absolutePaise = abs(paise)
        let rupees = absolutePaise / 100
        let remainingPaise = absolutePaise % 100
        return "\(rupees).\(String(format: "%02d", remainingPaise))"
    }

    private var isEditing: Bool {
        transaction != nil
    }

    private var isOffline: Bool {
        !network.isConnected
    }

    var body: some View {
        NavigationStack {
            Form {
                if isOffline {
                    Section {
                        OfflineBanner(
                            message: "You're offline. Connect to the internet to add a transaction."
                        )
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                }

                Section("Details") {
                    if isEditing {
                        LabeledContent("Type", value: type.label)
                    } else {
                        Picker("Type", selection: $type) {
                            ForEach([TransactionType.expense, .income, .transfer]) { item in
                                Text(item.label).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    TextField("Amount (₹)", text: $amountText)
                        .keyboardType(.decimalPad)
                        .accessibilityLabel("Amount in rupees")

                    DatePicker(
                        "Date & time",
                        selection: $date,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .datePickerStyle(.compact)
                    .accessibilityLabel("Transaction date and time")

                    TextField("Description", text: $description, axis: .vertical)
                        .lineLimit(1...3)
                        .accessibilityLabel("Description, optional")
                }

                Section {
                    if isLoadingOptions {
                        HStack(spacing: 10) {
                            ProgressView()
                                .accessibilityHidden(true)
                            Text("Loading accounts…")
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Loading accounts and categories")
                        .accessibilityAddTraits(.updatesFrequently)
                    } else if accounts.isEmpty {
                        if let loadError {
                            ErrorBanner(message: loadError, onRetry: {
                                Task { await loadOptions() }
                            })
                        } else {
                            Text("No accounts found. Add one in the Accounts tab first.")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        if let loadError {
                            ErrorBanner(message: loadError, onRetry: {
                                Task { await loadOptions() }
                            })
                        }
                        if type == .transfer {
                            Picker("From account", selection: $accountId) {
                                ForEach(accounts) { account in
                                    Text(account.name).tag(account.id)
                                }
                            }
                            Picker("To account", selection: $toAccountId) {
                                ForEach(destinationAccounts) { account in
                                    Text(account.name).tag(account.id)
                                }
                            }
                            .disabled(destinationAccounts.isEmpty)
                        } else {
                            Picker("Account", selection: $accountId) {
                                ForEach(accounts) { account in
                                    Text(account.name).tag(account.id)
                                }
                            }
                        }
                    }
                } header: {
                    Text(type == .transfer ? "Transfer accounts" : "Account")
                } footer: {
                    if let accountHint {
                        Text(accountHint)
                    }
                }

                if type != .transfer {
                    Section {
                        NavigationLink {
                            TransactionCategoryPickerView(
                                categories: filteredCategories,
                                subcategories: subcategories,
                                selectedCategoryId: categoryId,
                                selectedSubcategory: subCategory
                            ) { selectedCategoryId, selectedSubcategory in
                                categoryId = selectedCategoryId ?? ""
                                subCategory = selectedSubcategory ?? ""
                            }
                        } label: {
                            HStack {
                                Label("Category", systemImage: "tag")
                                Spacer()
                                Text(categorySelectionLabel)
                                    .foregroundStyle(categoryId.isEmpty ? .secondary : .primary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                        .disabled(isLoadingOptions || accounts.isEmpty)
                        .accessibilityLabel("Category and subcategory")
                        .accessibilityValue(categorySelectionLabel)
                        .accessibilityHint("Choose a category and optional subcategory")
                    } footer: {
                        Text("Choose a category and, if needed, a subcategory.")
                    }
                }

                if let saveError {
                    Section {
                        ErrorBanner(message: saveError)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(LiquidBackground())
            .navigationTitle(isEditing ? "Edit Transaction" : "New Transaction")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        if isSaving {
                            ProgressView()
                                .accessibilityHidden(true)
                        } else {
                            Text(isEditing ? "Save Changes" : "Save")
                        }
                    }
                    .disabled(!canSave || isSaving || isOffline)
                    .accessibilityLabel(isEditing ? "Save transaction changes" : "Save transaction")
                    .accessibilityValue(isSaving ? "Saving" : "")
                    .accessibilityHint(isOffline ? "Unavailable while offline" : "")
                }
            }
            .task {
                await loadOptions()
            }
            .onChange(of: type) { _, newType in
                if newType == .transfer {
                    categoryId = ""
                    subCategory = ""
                    ensureDestinationAccount()
                } else if !filteredCategories.contains(where: { $0.id == categoryId }) {
                    categoryId = ""
                    subCategory = ""
                }
            }
            .onChange(of: accountId) { _, _ in
                if type == .transfer {
                    ensureDestinationAccount()
                }
            }
            .onChange(of: categoryId) { _, _ in
                if !filteredSubcategories.contains(where: { $0.name == subCategory }) {
                    subCategory = ""
                }
            }
            .onChange(of: saveError) { _, message in
                guard let message else { return }
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }

    private var filteredCategories: [Category] {
        categories.filter { $0.transactionType == type }
    }

    private var destinationAccounts: [Account] {
        accounts.filter { $0.id != accountId }
    }

    private var accountHint: String? {
        guard !isLoadingOptions, type == .transfer, loadError == nil else { return nil }
        if accounts.count == 1 {
            return "Add another account in the Accounts tab to record a transfer."
        }
        return nil
    }

    private var filteredSubcategories: [Subcategory] {
        subcategories
            .filter { $0.categoryId == categoryId }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var categorySelectionLabel: String {
        guard let category = categories.first(where: { $0.id == categoryId }) else {
            return "None"
        }
        guard let subCategory = subCategory.trimmedNilIfEmpty else {
            return category.name
        }
        return "\(category.name) · \(subCategory)"
    }

    private var canSave: Bool {
        guard !accountId.isEmpty else { return false }
        if type == .transfer {
            guard !toAccountId.isEmpty, toAccountId != accountId else { return false }
        }
        guard let paise = AmountParser.paise(from: amountText), paise > 0 else { return false }
        return true
    }

    private func ensureDestinationAccount() {
        guard !isLoadingOptions else { return }
        let available = destinationAccounts
        if toAccountId.isEmpty ||
            toAccountId == accountId ||
            !available.contains(where: { $0.id == toAccountId }) {
            toAccountId = available.first?.id ?? ""
        }
    }

    private func loadOptions() async {
        isLoadingOptions = true
        loadError = nil
        do {
            async let accountsRequest = auth.api.accounts()
            async let categoriesRequest = auth.api.categories()
            async let subcategoriesRequest = auth.api.subcategories()
            let loadedAccounts = try await accountsRequest
            let loadedCategories = try await categoriesRequest
            let loadedSubcategories = try? await subcategoriesRequest
            accounts = loadedAccounts.filter { $0.isActive ?? true }
            categories = loadedCategories
            subcategories = loadedSubcategories ?? []
            if accountId.isEmpty {
                accountId = accounts.first?.id ?? ""
            } else if !accounts.contains(where: { $0.id == accountId }) {
                accountId = accounts.first?.id ?? ""
            }
            if toAccountId.isEmpty ||
                toAccountId == accountId ||
                !accounts.contains(where: { $0.id == toAccountId }) {
                toAccountId = accounts.first(where: { $0.id != accountId })?.id ?? ""
            }
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
        isLoadingOptions = false
    }

    private func save() async {
        guard let paise = AmountParser.paise(from: amountText), paise > 0 else {
            saveError = "Enter a valid amount."
            return
        }
        guard !accountId.isEmpty else {
            saveError = "Choose an account."
            return
        }
        if type == .transfer {
            guard !toAccountId.isEmpty else {
                saveError = "Choose a destination account."
                return
            }
            guard toAccountId != accountId else {
                saveError = "Choose two different accounts for a transfer."
                return
            }
        }

        isSaving = true
        saveError = nil
        defer { isSaving = false }

        do {
            let savedTransaction: Transaction
            let destinationAccountId = type == .transfer ? toAccountId : nil
            let selectedCategoryId = type == .transfer || categoryId.isEmpty ? nil : categoryId
            let selectedSubCategory = type == .transfer || subCategory.isEmpty ? nil : subCategory

            if let transaction {
                savedTransaction = try await auth.api.updateTransaction(
                    id: transaction.id,
                    accountId: accountId,
                    toAccountId: destinationAccountId,
                    date: date,
                    amountPaise: paise,
                    type: type,
                    categoryId: selectedCategoryId,
                    subCategory: selectedSubCategory,
                    description: description
                )
            } else {
                savedTransaction = try await auth.api.createTransaction(
                    accountId: accountId,
                    toAccountId: destinationAccountId,
                    date: date,
                    amountPaise: paise,
                    type: type,
                    categoryId: selectedCategoryId,
                    subCategory: selectedSubCategory,
                    description: description
                )
            }

            NotificationCenter.default.post(
                name: .transactionsChanged,
                object: savedTransaction,
                userInfo: ["action": isEditing ? "updated" : "created"]
            )
            onSaved()
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
