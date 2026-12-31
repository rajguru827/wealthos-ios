import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {
    var month: String = MonthKey.key(for: Date())
    var review: MonthlyReview?
    var isLoading = false
    var errorMessage: String?

    var canGoForward: Bool {
        month < MonthKey.key(for: Date())
    }

    func selectMonth(_ newMonth: String) {
        guard newMonth != month else { return }
        errorMessage = nil
        month = newMonth
    }

    func load(using api: APIClient) async {
        let targetMonth = month
        if review?.month != targetMonth {
            review = nil
        }
        isLoading = true
        errorMessage = nil
        defer {
            if month == targetMonth {
                isLoading = false
            }
        }

        do {
            let loaded = try await api.monthlyReview(month: targetMonth)
            guard month == targetMonth else { return }
            review = loaded
        } catch is CancellationError {
            return
        } catch {
            guard month == targetMonth else { return }
            errorMessage = error.localizedDescription
        }
    }
}
