import Foundation

extension Notification.Name {
    static let transactionsChanged = Notification.Name("wealthos.transactionsChanged")
    static let accountsChanged = Notification.Name("wealthos.accountsChanged")
    static let categoriesChanged = Notification.Name("wealthos.categoriesChanged")
}

struct ToastMessage: Identifiable, Equatable {
    enum Style: Equatable {
        case success
        case error
        case info
    }

    let id = UUID()
    let message: String
    let style: Style

    static func savedTransaction() -> ToastMessage {
        ToastMessage(message: "Transaction added", style: .success)
    }

    static func updatedTransaction() -> ToastMessage {
        ToastMessage(message: "Transaction updated", style: .success)
    }

    static func deletedTransaction() -> ToastMessage {
        ToastMessage(message: "Transaction deleted", style: .info)
    }

    static func serverSaved() -> ToastMessage {
        ToastMessage(message: "Server URL saved", style: .success)
    }
}
