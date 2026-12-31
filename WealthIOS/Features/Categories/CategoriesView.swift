import PopupView
import SwiftUI

struct CategoriesView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(NetworkMonitor.self) private var network
    @State private var model = CategoriesViewModel()
    @State private var filter: CategoryFilter = .all
    @State private var formRoute: CategoryFormRoute?
    @State private var subcategoryRoute: SubcategoryFormRoute?
    @State private var expandedCategoryIds: Set<String> = []
    @State private var didSetDefaultExpansion = false
    @State private var syncingSubcategories = false
    @State private var toast: ToastMessage?
    @State private var deleteAlertMessage: String?

    private var sections: [CategorySection] {
        model.sections(for: filter)
    }

    var body: some View {
        Group {
            if model.isLoading && model.categories.isEmpty {
                ScrollView {
                    LoadingStateView(
                        title: "Loading categories…",
                        message: "Fetching your categories, subcategories and how they're used."
                    )
                    .cardStyle()
                    .padding(20)
                }
                .background(LiquidBackground())
            } else if model.categories.isEmpty {
                emptyContent
            } else {
                categoriesList
            }
        }
        .navigationTitle("Categories")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        formRoute = .create
                    } label: {
                        Label("New Category", systemImage: "tag")
                    }

                    Button {
                        subcategoryRoute = .create(categoryId: nil)
                    } label: {
                        Label("New Subcategory", systemImage: "tag.fill")
                    }

                    Divider()

                    Button {
                        Task { await syncSubcategories() }
                    } label: {
                        Label("Sync Subcategories", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(syncingSubcategories || isOffline)
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add")
                .accessibilityHint("Add a category or subcategory, or sync subcategories")
            }
        }
        .task {
            await model.load(using: auth.api)
            applyDefaultExpansionIfNeeded()
        }
        .sheet(item: $formRoute) { route in
            CategoryFormView(route: route) { saved in
                model.upsert(saved)
                let message: String
                if case .create = route {
                    message = "Category added"
                } else {
                    message = "Category updated"
                }
                toast = ToastMessage(message: message, style: .success)
            }
        }
        .sheet(item: $subcategoryRoute) { route in
            SubcategoryFormView(
                route: route,
                categories: model.categories
            ) { saved in
                model.upsertSubcategory(saved)
                expandedCategoryIds.insert(saved.categoryId)
                let message: String
                if case .create = route {
                    message = "Subcategory added"
                } else {
                    message = "Subcategory updated"
                }
                toast = ToastMessage(message: message, style: .success)
                Task { await model.refreshSubcategories(using: auth.api) }
            }
        }
        .alert(
            "Can't delete",
            isPresented: deleteAlertPresented
        ) {
            Button("OK", role: .cancel) {
                deleteAlertMessage = nil
            }
        } message: {
            Text(deleteAlertMessage ?? "")
        }
        .onChange(of: model.errorMessage) { _, message in
            guard let message else { return }
            AccessibilityNotification.Announcement(message).post()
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

    private var isOffline: Bool {
        !network.isConnected
    }

    private var deleteAlertPresented: Binding<Bool> {
        Binding(
            get: { deleteAlertMessage != nil },
            set: { presented in
                if !presented { deleteAlertMessage = nil }
            }
        )
    }

    private func reload() {
        Task {
            await model.load(using: auth.api)
            applyDefaultExpansionIfNeeded()
        }
    }

    private func applyDefaultExpansionIfNeeded() {
        guard !didSetDefaultExpansion, !model.categories.isEmpty else { return }
        didSetDefaultExpansion = true
        let withSubcategories = model.categories.filter {
            model.subcategoryCount(for: $0) > 0
        }
        expandedCategoryIds = Set(withSubcategories.map(\.id))
    }

    private func toggleExpanded(_ category: Category) {
        if expandedCategoryIds.contains(category.id) {
            expandedCategoryIds.remove(category.id)
        } else {
            expandedCategoryIds.insert(category.id)
        }
    }

    private func syncSubcategories() async {
        guard !syncingSubcategories else { return }
        guard !isOffline else {
            deleteAlertMessage = "Connect to the internet to sync subcategories."
            return
        }
        syncingSubcategories = true
        defer { syncingSubcategories = false }

        do {
            let created = try await model.syncSubcategories(using: auth.api)
            let expanded = model.categories.filter { model.subcategoryCount(for: $0) > 0 }
            for category in expanded {
                expandedCategoryIds.insert(category.id)
            }
            if created > 0 {
                toast = ToastMessage(
                    message: "\(created) subcategor\(created == 1 ? "y" : "ies") imported",
                    style: .success
                )
            } else {
                toast = ToastMessage(message: "Subcategories are up to date", style: .info)
            }
        } catch {
            deleteAlertMessage = error.localizedDescription
        }
    }

    @ViewBuilder
    private var emptyContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let error = model.errorMessage {
                    if isOffline {
                        OfflineStateView(
                            message: "Connect to the internet to load your categories.",
                            onRetry: reload
                        )
                        .cardStyle()
                    } else {
                        StatusStateView(
                            systemImage: "exclamationmark.triangle",
                            title: "Couldn't load categories",
                            message: error,
                            actionTitle: "Try again",
                            action: reload
                        )
                        .cardStyle()
                    }
                } else {
                    EmptyStateView(
                        systemImage: "tag",
                        title: "No categories yet",
                        message: "Add categories like Groceries or Salary to organize your transactions."
                    )
                    .cardStyle()

                    if filter == .all {
                        Button {
                            formRoute = .create
                        } label: {
                            Label("Add category", systemImage: "plus")
                                .frame(maxWidth: .infinity)
                        }
                        .liquidProminentButton()
                        .accessibilityLabel("Add category")
                    } else {
                        Button {
                            filter = .all
                        } label: {
                            Label("Show all categories", systemImage: "line.3.horizontal.decrease.circle")
                                .frame(maxWidth: .infinity)
                        }
                        .liquidProminentButton()
                        .accessibilityLabel("Show all categories")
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
            applyDefaultExpansionIfNeeded()
        }
    }

    private var categoriesList: some View {
        List {
            if isOffline {
                Section {
                    OfflineBanner(
                        message: "You're offline. Showing the last loaded categories.",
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
                Picker("Filter categories", selection: $filter) {
                    ForEach(CategoryFilter.allCases) { item in
                        Text(item.label).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))
                .accessibilityLabel("Filter categories")
                .accessibilityValue(filter.label)
            }

            if sections.isEmpty {
                Section {
                    EmptyStateView(
                        systemImage: "line.3.horizontal.decrease.circle",
                        title: "No \(filter.label.lowercased()) categories",
                        message: "Try another filter or add a new category."
                    )
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            } else {
                ForEach(sections) { section in
                    Section {
                        ForEach(section.items) { category in
                            categoryRows(category)
                        }
                    } header: {
                        HStack {
                            Text(section.type.label)
                            Spacer()
                            Text("\(section.items.count)")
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
            applyDefaultExpansionIfNeeded()
        }
    }

    @ViewBuilder
    private func categoryRows(_ category: Category) -> some View {
        let isExpanded = expandedCategoryIds.contains(category.id)
        let subs = model.subcategories(for: category)

        HStack(spacing: 8) {
            Button {
                formRoute = .edit(category)
            } label: {
                CategoryRow(
                    category: category,
                    usage: model.usage(for: category),
                    subcategoryCount: subs.count
                )
            }
            .buttonStyle(.plain)

            Button {
                toggleExpanded(category)
            } label: {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isExpanded ? "Collapse \(category.name)" : "Expand \(category.name)")
            .accessibilityValue(
                subs.isEmpty
                    ? "No subcategories"
                    : "\(subs.count) subcategor\(subs.count == 1 ? "y" : "ies")"
            )
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                requestDelete(category)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .accessibilityAction(named: "Delete category") {
            requestDelete(category)
        }

        if isExpanded {
            if subs.isEmpty {
                Text("No subcategories yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 58)
                    .accessibilityLabel("No subcategories yet in \(category.name)")
            } else {
                ForEach(subs) { subcategory in
                    Button {
                        subcategoryRoute = .edit(subcategory, category: category)
                    } label: {
                        SubcategoryRow(
                            subcategory: subcategory,
                            parent: category,
                            usageText: model.subcategoryUsageText(for: subcategory)
                        )
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            requestDeleteSubcategory(subcategory)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                    .accessibilityAction(named: "Delete subcategory") {
                        requestDeleteSubcategory(subcategory)
                    }
                }
            }

            Button {
                subcategoryRoute = .create(categoryId: category.id)
            } label: {
                Label("Add subcategory", systemImage: "plus.circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.indigo)
                    .padding(.leading, 46)
                    .padding(.vertical, 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add subcategory to \(category.name)")
        }
    }

    private func requestDelete(_ category: Category) {
        if let usage = model.usage(for: category), usage.isInUse {
            deleteAlertMessage = usage.blockingMessage
            return
        }
        Task { await delete(category) }
    }

    private func delete(_ category: Category) async {
        do {
            try await model.delete(category, using: auth.api)
            expandedCategoryIds.remove(category.id)
            toast = ToastMessage(message: "\(category.name) deleted", style: .info)
        } catch {
            deleteAlertMessage = error.localizedDescription
        }
    }

    private func requestDeleteSubcategory(_ subcategory: Subcategory) {
        let count = model.subcategoryUsageCount(for: subcategory)
        if count > 0 {
            deleteAlertMessage =
                "This subcategory is still used by \(count) transaction\(count == 1 ? "" : "s"). Reassign or delete those first."
            return
        }
        Task { await deleteSubcategory(subcategory) }
    }

    private func deleteSubcategory(_ subcategory: Subcategory) async {
        do {
            try await model.deleteSubcategory(subcategory, using: auth.api)
            toast = ToastMessage(message: "\(subcategory.name) deleted", style: .info)
        } catch {
            deleteAlertMessage = error.localizedDescription
        }
    }
}

private struct CategoryRow: View {
    let category: Category
    let usage: CategoryUsage?
    let subcategoryCount: Int

    var body: some View {
        let color = category.displayColor
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(color.opacity(0.16))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).liquidSpecularStroke(lineWidth: 0.8))
                    .frame(width: 42, height: 42)
                Text(category.displayEmoji)
                    .font(.system(size: 20))
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(category.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if category.isSystem == true {
                        Text("Default")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.14), in: Capsule())
                    }
                    if subcategoryCount > 0 {
                        Text("\(subcategoryCount) sub\(subcategoryCount == 1 ? "" : "s")")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.indigo)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.indigo.opacity(0.12), in: Capsule())
                            .lineLimit(1)
                    }
                }
                Text(usageText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(category.name), \(category.resolvedType.label)")
        .accessibilityValue(accessibilityValue)
        .accessibilityHint("Edit category")
    }

    private var usageText: String {
        guard let usage else { return "Not in use" }
        return usage.isInUse ? "Used by \(usage.summary)" : "Not in use"
    }

    private var accessibilityValue: String {
        var parts = [usageText]
        if subcategoryCount > 0 {
            parts.append("\(subcategoryCount) subcategor\(subcategoryCount == 1 ? "y" : "ies")")
        }
        return parts.joined(separator: ", ")
    }
}

private struct SubcategoryRow: View {
    let subcategory: Subcategory
    let parent: Category
    let usageText: String

    private var color: Color {
        if let hex = subcategory.color?.trimmedNilIfEmpty {
            return Color(hex: hex, fallback: parent.displayColor.hexString() ?? "#6366F1")
        }
        return parent.displayColor
    }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Capsule()
                    .fill(Color.secondary.opacity(0.18))
                    .frame(width: 1.5, height: 24)
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(color.opacity(0.16))
                        .frame(width: 28, height: 28)
                    if let emoji = subcategory.displayEmoji {
                        Text(emoji)
                            .font(.system(size: 15))
                    } else {
                        Circle()
                            .fill(color)
                            .frame(width: 8, height: 8)
                    }
                }
            }
            .padding(.leading, 34)
            .accessibilityHidden(true)

            Text(subcategory.name)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)

            Spacer(minLength: 8)

            Text(usageText)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(subcategory.name), subcategory of \(parent.name)")
        .accessibilityValue(usageText)
        .accessibilityHint("Edit subcategory")
    }
}
