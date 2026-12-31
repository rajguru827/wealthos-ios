import Combine
import SwiftUI

struct HomeView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(NetworkMonitor.self) private var network
    @State private var model = HomeViewModel()

    private let categoryColors: [Color] = [.indigo, .teal, .orange, .pink, .purple]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    content
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .background(LiquidBackground())
            .toolbar(.hidden, for: .navigationBar)
            .refreshable {
                await auth.api.refreshFromServer {
                    await model.load(using: auth.api)
                }
            }
            .task(id: model.month) {
                await model.load(using: auth.api)
            }
            .onReceive(NotificationCenter.default.publisher(for: .transactionsChanged)) { _ in
                Task { await model.load(using: auth.api) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .accountsChanged)) { _ in
                Task { await model.load(using: auth.api) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .categoriesChanged)) { _ in
                Task { await model.load(using: auth.api) }
            }
            .onChange(of: model.errorMessage) { _, message in
                guard let message else { return }
                AccessibilityNotification.Announcement(message).post()
            }
            .onChange(of: network.isConnected) { _, connected in
                if connected, model.errorMessage != nil {
                    retryLoad()
                }
            }
        }
    }

    private var isOffline: Bool {
        !network.isConnected
    }

    private func retryLoad() {
        Task { await model.load(using: auth.api) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(greeting)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Text(firstName)
                .font(.largeTitle.bold())
            HStack(spacing: 10) {
                Button {
                    model.selectMonth(MonthKey.shifting(model.month, by: -1))
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.footnote.weight(.bold))
                        .frame(width: 30, height: 30)
                }
                .liquidIconButton()
                .accessibilityLabel("Previous month")

                Text(MonthKey.label(model.month))
                    .font(.subheadline.weight(.semibold))
                    .frame(minWidth: 140, alignment: .center)
                    .accessibilityLabel("Month")
                    .accessibilityValue(MonthKey.label(model.month))

                Button {
                    model.selectMonth(MonthKey.shifting(model.month, by: 1))
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.bold))
                        .frame(width: 30, height: 30)
                }
                .liquidIconButton()
                .disabled(!model.canGoForward)
                .opacity(model.canGoForward ? 1 : 0.35)
                .accessibilityLabel("Next month")
                .accessibilityHint(model.canGoForward ? "Shows the next month" : "You are already on the latest month")
            }
            .padding(.top, 8)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoading && model.review == nil {
            LoadingStateView(
                title: "Loading your month…",
                message: "Fetching income, spending and net worth for \(MonthKey.label(model.month))."
            )
            .cardStyle()
        } else if let review = model.review {
            if isOffline {
                OfflineBanner(
                    message: "You're offline. Showing the last loaded summary.",
                    onRetry: retryLoad
                )
            } else if let error = model.errorMessage {
                ErrorBanner(message: error, onRetry: retryLoad)
            }
            cashflowCard(review)
            if !review.highlights.isEmpty {
                highlightsSection(review.highlights)
            }
            metricsRow(review)
            if !review.topCategories.isEmpty {
                topCategoriesSection(review.topCategories)
            }
            if !review.tasks.isEmpty {
                tasksSection(review.tasks)
            }
            netWorthSection(review)
        } else if let error = model.errorMessage {
            if isOffline {
                OfflineStateView(
                    message: "Connect to the internet to load your \(MonthKey.label(model.month)) summary.",
                    onRetry: retryLoad
                )
                .cardStyle()
            } else {
                StatusStateView(
                    systemImage: "exclamationmark.triangle",
                    title: "Couldn't load your summary",
                    message: error,
                    actionTitle: "Try again",
                    action: retryLoad
                )
                .cardStyle()
            }
        } else {
            VStack(alignment: .leading, spacing: 16) {
                EmptyStateView(
                    systemImage: "chart.line.uptrend.xyaxis",
                    title: "No summary for this month",
                    message: "Once there are transactions for \(MonthKey.label(model.month)), your monthly summary will appear here."
                )
                .cardStyle()
                Button {
                    retryLoad()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .liquidGlassButton()
                .controlSize(.large)
                .accessibilityLabel("Refresh monthly summary")
            }
        }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }

    private var firstName: String {
        guard let name = auth.user?.name.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty else {
            return "Welcome"
        }
        return name.split(separator: " ").first.map(String.init) ?? name
    }

    private func cashflowCard(_ review: MonthlyReview) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Net cash flow")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.82))
                Spacer()
                Text("\(Int(review.cashflow.savingsRate.rounded()))% saved")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.18), in: Capsule())
                    .foregroundStyle(.white)
            }

            Text(MoneyFormatter.currency(review.cashflow.surplus, signed: true))
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.7)
                .lineLimit(1)

            HStack(spacing: 6) {
                Image(systemName: review.change.surplus >= 0 ? "arrow.up.right" : "arrow.down.right")
                Text(comparisonText(review))
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(.white.opacity(0.86))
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
        .accessibilityLabel("Net cash flow")
        .accessibilityValue(
            "\(MoneyFormatter.currency(review.cashflow.surplus, signed: true)). " +
            "\(Int(review.cashflow.savingsRate.rounded())) percent saved. " +
            comparisonText(review)
        )
    }

    private func comparisonText(_ review: MonthlyReview) -> String {
        let label = MonthKey.label(review.previous.month)
        let change = review.change.surplus
        if change > 0 {
            return "Up \(MoneyFormatter.currency(change)) vs \(label)"
        }
        if change < 0 {
            return "Down \(MoneyFormatter.currency(abs(change))) vs \(label)"
        }
        return "Same as \(label)"
    }

    private func highlightsSection(_ highlights: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Highlights")
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(highlights.enumerated()), id: \.offset) { _, highlight in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text(highlight)
                                .font(.subheadline)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }

    private func metricsRow(_ review: MonthlyReview) -> some View {
        HStack(spacing: 12) {
            metricCard(
                title: "Income",
                amount: review.cashflow.income,
                icon: "arrow.down.left",
                tint: .green,
                caption: MonthKey.label(review.month)
            )
            metricCard(
                title: "Spending",
                amount: review.cashflow.outflow,
                icon: "arrow.up.right",
                tint: .orange,
                caption: "\(review.cashflow.txCount) transaction\(review.cashflow.txCount == 1 ? "" : "s")"
            )
        }
    }

    private func metricCard(
        title: String,
        amount: Int,
        icon: String,
        tint: Color,
        caption: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(MoneyFormatter.currency(amount))
                .font(.title3.bold())
                .monospacedDigit()
                .minimumScaleFactor(0.65)
                .lineLimit(1)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .liquidGlass(cornerRadius: 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(MoneyFormatter.currency(amount)). \(caption)")
    }

    private func topCategoriesSection(_ categories: [ReviewCategoryRow]) -> some View {
        let maxAmount = categories.map(\.amount).max() ?? 1
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Top spending")
            Card {
                VStack(spacing: 14) {
                    ForEach(Array(categories.enumerated()), id: \.offset) { index, category in
                        categoryRow(
                            category: category,
                            color: categoryColors[index % categoryColors.count],
                            maxAmount: maxAmount
                        )
                        if index < categories.count - 1 {
                            Divider()
                        }
                    }
                }
            }
        }
    }

    private func categoryRow(category: ReviewCategoryRow, color: Color, maxAmount: Int) -> some View {
        let fraction = maxAmount > 0 ? Double(category.amount) / Double(maxAmount) : 0
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(category.name)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(MoneyFormatter.currency(category.amount))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.secondary.opacity(0.14))
                    Capsule()
                        .fill(color)
                        .frame(width: max(8, geometry.size.width * fraction))
                }
            }
            .frame(height: 6)

            if category.previousAmount == 0 {
                Text("No spend last month")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if category.change > 0 {
                Text("\(MoneyFormatter.currency(category.change)) more than last month")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else if category.change < 0 {
                Text("\(MoneyFormatter.currency(abs(category.change))) less than last month")
                    .font(.caption)
                    .foregroundStyle(.green)
            } else {
                Text("Same as last month")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(category.name), \(MoneyFormatter.currency(category.amount))")
        .accessibilityValue(categoryComparisonText(category))
        .accessibilityAddTraits(.isStaticText)
    }

    private func categoryComparisonText(_ category: ReviewCategoryRow) -> String {
        if category.previousAmount == 0 {
            return "No spend last month"
        }
        if category.change > 0 {
            return "\(MoneyFormatter.currency(category.change)) more than last month"
        }
        if category.change < 0 {
            return "\(MoneyFormatter.currency(abs(category.change))) less than last month"
        }
        return "Same as last month"
    }

    private func tasksSection(_ tasks: [ReviewTask]) -> some View {
        let visibleTasks = Array(tasks.prefix(3))
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Needs attention")
            Card {
                VStack(spacing: 14) {
                    ForEach(Array(visibleTasks.enumerated()), id: \.element.id) { index, task in
                        taskRow(task)
                        if index < visibleTasks.count - 1 {
                            Divider()
                        }
                    }
                    if tasks.count > visibleTasks.count {
                        Text("+ \(tasks.count - visibleTasks.count) more in Monthly Review")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private func taskRow(_ task: ReviewTask) -> some View {
        let style = severityStyle(task.severity)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: style.icon)
                .foregroundStyle(style.color)
                .font(.body)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.subheadline.weight(.semibold))
                Text(task.detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Next: \(task.actionLabel)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.indigo)
                    .padding(.top, 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(task.title). \(task.detail)")
        .accessibilityValue("Next step: \(task.actionLabel)")
    }

    private func severityStyle(_ severity: ReviewSeverity) -> (icon: String, color: Color) {
        switch severity {
        case .critical:
            return ("exclamationmark.octagon.fill", .red)
        case .warning:
            return ("exclamationmark.triangle.fill", .orange)
        case .info:
            return ("info.circle.fill", .blue)
        }
    }

    @ViewBuilder
    private func netWorthSection(_ review: MonthlyReview) -> some View {
        if let latest = review.netWorth.latest {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Net worth")
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(MoneyFormatter.currency(latest.total))
                            .font(.title2.bold())
                            .monospacedDigit()
                        if let change = review.netWorth.change, change != 0 {
                            HStack(spacing: 4) {
                                Image(systemName: change > 0 ? "arrow.up.right" : "arrow.down.right")
                                Text("\(MoneyFormatter.currency(abs(change))) since last snapshot")
                            }
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(change > 0 ? Color.green : Color.orange)
                        } else {
                            Text("Latest snapshot")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Net worth")
                    .accessibilityValue(netWorthAccessibilityValue(latest: latest, review: review))
                }
            }
        }
    }

    private func netWorthAccessibilityValue(latest: ReviewNetWorthSnapshot, review: MonthlyReview) -> String {
        let total = MoneyFormatter.currency(latest.total)
        if let change = review.netWorth.change, change != 0 {
            return "\(total). \(MoneyFormatter.currency(abs(change))) \(change > 0 ? "up" : "down") since last snapshot"
        }
        return "\(total). Latest snapshot"
    }
}
