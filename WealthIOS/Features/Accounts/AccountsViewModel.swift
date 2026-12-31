import Foundation
import Observation
import SwiftUI

extension AccountType {
    var label: String {
        switch self {
        case .bank: return "Bank"
        case .creditCard: return "Credit Card"
        case .wallet: return "Wallet"
        case .cash: return "Cash"
        case .investment: return "Investment"
        }
    }

    var pluralLabel: String {
        switch self {
        case .bank: return "Bank Accounts"
        case .creditCard: return "Credit Cards"
        case .wallet: return "Wallets"
        case .cash: return "Cash"
        case .investment: return "Investments"
        }
    }

    var systemImage: String {
        switch self {
        case .bank: return "building.columns.fill"
        case .creditCard: return "creditcard.fill"
        case .wallet: return "wallet.pass.fill"
        case .cash: return "banknote.fill"
        case .investment: return "chart.line.uptrend.xyaxis"
        }
    }

    var tint: Color {
        switch self {
        case .bank: return .blue
        case .creditCard: return .purple
        case .wallet: return .orange
        case .cash: return .green
        case .investment: return .indigo
        }
    }
}

struct AccountGroup: Identifiable {
    let type: AccountType
    let accounts: [Account]

    var id: AccountType { type }
}

@MainActor
@Observable
final class AccountsViewModel {
    var accounts: [Account] = []
    var isLoading = false
    var errorMessage: String?

    var totalBalance: Int {
        accounts.reduce(0) { $0 + $1.balance }
    }

    var creditOwed: Int {
        accounts
            .filter { $0.accountType == .creditCard && $0.balance < 0 }
            .reduce(0) { $0 + abs($1.balance) }
    }

    var activeCount: Int {
        accounts.filter(\.isEnabled).count
    }

    func groupedAccounts() -> [AccountGroup] {
        AccountType.allCases.compactMap { type in
            let items = accounts.filter { $0.accountType == type }
            return items.isEmpty ? nil : AccountGroup(type: type, accounts: items)
        }
    }

    func load(using api: APIClient) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            accounts = try await api.accounts()
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func upsert(_ account: Account) {
        if let index = accounts.firstIndex(where: { $0.id == account.id }) {
            accounts[index] = account
        } else {
            accounts.append(account)
        }
        errorMessage = nil
        NotificationCenter.default.post(name: .accountsChanged, object: account)
    }

    func delete(_ account: Account, using api: APIClient) async throws {
        try await api.deleteAccount(id: account.id)
        accounts.removeAll { $0.id == account.id }
        errorMessage = nil
        NotificationCenter.default.post(name: .accountsChanged, object: account)
        // Deleting an account removes its transactions on the server.
        NotificationCenter.default.post(name: .transactionsChanged, object: nil)
    }
}
