import SwiftUI

enum AccountFormRoute: Identifiable {
    case create
    case edit(Account)

    var id: String {
        switch self {
        case .create: return "create"
        case .edit(let account): return account.id
        }
    }
}

struct AccountFormView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var auth
    @Environment(NetworkMonitor.self) private var network

    let route: AccountFormRoute
    let onSaved: (Account) -> Void

    @State private var name: String
    @State private var type: AccountType
    @State private var bank: String
    @State private var mask: String
    @State private var role: String
    @State private var openingBalance: String
    @State private var isSaving = false
    @State private var saveError: String?

    init(route: AccountFormRoute, onSaved: @escaping (Account) -> Void) {
        self.route = route
        self.onSaved = onSaved

        switch route {
        case .create:
            _name = State(initialValue: "")
            _type = State(initialValue: .bank)
            _bank = State(initialValue: "")
            _mask = State(initialValue: "")
            _role = State(initialValue: "")
            _openingBalance = State(initialValue: "0")
        case .edit(let account):
            _name = State(initialValue: account.name)
            _type = State(initialValue: account.accountType)
            _bank = State(initialValue: account.bank ?? "")
            _mask = State(initialValue: account.mask ?? "")
            _role = State(initialValue: account.role ?? "")
            _openingBalance = State(initialValue: "")
        }
    }

    private var editingAccount: Account? {
        if case .edit(let account) = route {
            return account
        }
        return nil
    }

    private var isEditing: Bool {
        editingAccount != nil
    }

    private var isOffline: Bool {
        !network.isConnected
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var balancePaise: Int? {
        let trimmed = openingBalance.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let isNegative = trimmed.hasPrefix("-")
        let magnitude = isNegative ? String(trimmed.dropFirst()) : trimmed
        let cleaned = magnitude.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.contains(where: \.isNumber),
              let value = AmountParser.paise(from: cleaned) else {
            return nil
        }
        return isNegative ? -value : value
    }

    private var balanceError: String? {
        guard !isEditing else { return nil }
        let trimmed = openingBalance.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "Enter an opening balance."
        }
        guard let balancePaise else {
            return "Enter a valid amount."
        }
        if balancePaise < 0 && type != .creditCard {
            return "Only credit cards can have a negative opening balance."
        }
        return nil
    }

    private var canSave: Bool {
        !trimmedName.isEmpty && balanceError == nil && !isSaving && !isOffline
    }

    var body: some View {
        NavigationStack {
            Form {
                if isOffline {
                    Section {
                        OfflineBanner(
                            message: "You're offline. Connect to the internet to save this account."
                        )
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                }

                if let saveError {
                    Section {
                        ErrorBanner(message: saveError)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    }
                }

                Section("Account") {
                    TextField("e.g. ICICI Savings", text: $name)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .accessibilityLabel("Account name")
                        .onChange(of: name) { _, value in
                            if value.count > 80 {
                                name = String(value.prefix(80))
                            }
                        }

                    Picker("Type", selection: $type) {
                        ForEach(AccountType.allCases) { accountType in
                            Label(accountType.label, systemImage: accountType.systemImage)
                                .tag(accountType)
                        }
                    }
                }

                Section {
                    TextField("e.g. ICICI", text: $bank)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .accessibilityLabel("Bank, optional")
                        .onChange(of: bank) { _, value in
                            if value.count > 80 {
                                bank = String(value.prefix(80))
                            }
                        }

                    TextField("Last 4 digits", text: $mask)
                        .keyboardType(.numberPad)
                        .accessibilityLabel("Account number last 4 digits, optional")
                        .onChange(of: mask) { _, value in
                            let digits = String(value.filter(\.isNumber).prefix(4))
                            if digits != value {
                                mask = digits
                            }
                        }

                    TextField("e.g. primary", text: $role)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityLabel("Role, optional")
                        .onChange(of: role) { _, value in
                            if value.count > 40 {
                                role = String(value.prefix(40))
                            }
                        }
                } header: {
                    Text("Details")
                } footer: {
                    Text("Bank, last 4 digits and role are optional.")
                }

                if let account = editingAccount {
                    Section {
                        LabeledContent("Current balance", value: MoneyFormatter.currency(account.balance))
                            .accessibilityElement(children: .combine)
                    } header: {
                        Text("Balance")
                    } footer: {
                        Text("Balance is updated by transactions and can't be edited here.")
                    }
                } else {
                    Section {
                        TextField("0", text: $openingBalance)
                            .keyboardType(.numbersAndPunctuation)
                            .accessibilityLabel("Opening balance in rupees")
                    } header: {
                        Text("Opening balance (₹)")
                    } footer: {
                        if let balanceError {
                            Text(balanceError)
                                .foregroundStyle(.red)
                        } else {
                            Text(
                                type == .creditCard
                                    ? "Enter a negative amount if you already owe this card."
                                    : "Starting balance. Later changes come from transactions."
                            )
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(LiquidBackground())
            .navigationTitle(isEditing ? "Edit Account" : "New Account")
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
                            Text("Save")
                        }
                    }
                    .disabled(!canSave)
                    .accessibilityLabel("Save account")
                    .accessibilityValue(isSaving ? "Saving" : "")
                }
            }
            .interactiveDismissDisabled(isSaving)
            .onChange(of: saveError) { _, message in
                guard let message else { return }
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }

    private func save() async {
        let name = trimmedName
        guard !name.isEmpty, canSave else { return }

        isSaving = true
        saveError = nil
        defer { isSaving = false }

        do {
            let saved: Account
            if let account = editingAccount {
                saved = try await auth.api.updateAccount(
                    id: account.id,
                    name: name,
                    type: type,
                    bank: bank,
                    mask: mask,
                    role: role
                )
            } else {
                guard let balancePaise, balanceError == nil else {
                    saveError = balanceError ?? "Enter a valid amount."
                    return
                }
                saved = try await auth.api.createAccount(
                    name: name,
                    type: type,
                    bank: bank,
                    mask: mask,
                    role: role,
                    openingBalancePaise: balancePaise
                )
            }
            onSaved(saved)
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
