import SwiftUI

private struct EmojiCatalogFile: Decodable {
    let emojis: [EmojiCatalogItem]
}

private struct EmojiCatalogItem: Decodable, Identifiable {
    let emoji: String
    let name: String
    let group: String

    var id: String { emoji }
}

private enum EmojiCatalog {
    static let items: [EmojiCatalogItem] = {
        guard let url = Bundle.main.url(forResource: "emoji-catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(EmojiCatalogFile.self, from: data) else {
            return []
        }
        return catalog.emojis
    }()

    static let groups: [String] = {
        var groups: [String] = []
        for item in items where groups.last != item.group {
            if !groups.contains(item.group) {
                groups.append(item.group)
            }
        }
        return groups
    }()
}

struct EmojiPickerView: View {
    @Environment(\.dismiss) private var dismiss

    let selectedEmoji: String
    let onSelect: (String) -> Void

    @State private var searchText = ""
    @State private var selectedGroup: String?

    private let columns = [GridItem(.adaptive(minimum: 46), spacing: 8)]

    private var groupedFilteredItems: [String: [EmojiCatalogItem]] {
        let filteredItems = EmojiCatalog.items.filter { item in
            let matchesGroup = selectedGroup == nil || item.group == selectedGroup
            let matchesSearch = searchText.isEmpty ||
                item.name.localizedCaseInsensitiveContains(searchText) ||
                item.emoji.localizedCaseInsensitiveContains(searchText)
            return matchesGroup && matchesSearch
        }
        return Dictionary(grouping: filteredItems, by: \.group)
    }

    private func visibleGroups(in groupedItems: [String: [EmojiCatalogItem]]) -> [String] {
        if searchText.isEmpty, let selectedGroup {
            return [selectedGroup]
        }
        return EmojiCatalog.groups.filter { groupedItems[$0]?.isEmpty == false }
    }

    var body: some View {
        let groupedItems = groupedFilteredItems
        let visibleGroups = visibleGroups(in: groupedItems)

        NavigationStack {
            VStack(spacing: 0) {
                groupPicker

                if EmojiCatalog.items.isEmpty {
                    ContentUnavailableView(
                        "Emoji picker unavailable",
                        systemImage: "face.smiling",
                        description: Text("Use the emoji keyboard to enter an icon.")
                    )
                } else if groupedItems.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    emojiGrid(groupedItems: groupedItems, visibleGroups: visibleGroups)
                }
            }
            .background(LiquidBackground())
            .navigationTitle("Choose Emoji")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Search \(EmojiCatalog.items.count) emojis")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
    }

    private var groupPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                groupButton(title: "All", group: nil)
                ForEach(EmojiCatalog.groups, id: \.self) { group in
                    groupButton(title: group, group: group)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .accessibilityLabel("Emoji categories")
    }

    private func emojiGrid(
        groupedItems: [String: [EmojiCatalogItem]],
        visibleGroups: [String]
    ) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                ForEach(visibleGroups, id: \.self) { group in
                    if let items = groupedItems[group], !items.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(group)
                                .font(.headline)
                                .padding(.horizontal, 18)
                                .accessibilityAddTraits(.isHeader)

                            LazyVGrid(columns: columns, spacing: 8) {
                                ForEach(items) { item in
                                    emojiButton(item)
                                }
                            }
                            .padding(.horizontal, 14)
                        }
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
    }

    private func groupButton(title: String, group: String?) -> some View {
        let isSelected = selectedGroup == group
        return Button {
            selectedGroup = group
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    isSelected ? Color.indigo : Color.secondary.opacity(0.12),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func emojiButton(_ item: EmojiCatalogItem) -> some View {
        let isSelected = item.emoji == selectedEmoji
        return Button {
            onSelect(item.emoji)
            dismiss()
        } label: {
            Text(item.emoji)
                .font(.system(size: 27))
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(
                    isSelected ? Color.indigo.opacity(0.16) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.indigo.opacity(0.65), lineWidth: 1.5)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.name)
        .accessibilityValue(isSelected ? "Selected" : "")
        .accessibilityHint("Select this emoji")
    }
}
