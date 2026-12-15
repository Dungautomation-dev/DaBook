import SwiftUI

enum BookshelfFilter: Hashable {
    case all
    case reading
    case uncategorized
    case category(UUID)
}

struct CategoryBarView: View {
    let categories: [BookCategory]
    @Binding var selectedFilter: BookshelfFilter
    let onAddCategory: () -> Void
    let onDeleteCategory: (BookCategory) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                pillButton(title: "Tất cả", icon: "books.vertical", isSelected: selectedFilter == .all) {
                    selectedFilter = .all
                }
                pillButton(title: "Đang đọc", icon: "book", isSelected: selectedFilter == .reading) {
                    selectedFilter = .reading
                }
                pillButton(title: "Chưa phân loại", icon: "tray", isSelected: selectedFilter == .uncategorized) {
                    selectedFilter = .uncategorized
                }

                ForEach(categories) { category in
                    pillButton(
                        title: category.name,
                        icon: category.isAutoFromFolder ? "folder" : "tag",
                        count: category.books.count,
                        isSelected: selectedFilter == .category(category.id)
                    ) {
                        selectedFilter = .category(category.id)
                    }
                    .contextMenu {
                        Button(role: .destructive) {
                            if selectedFilter == .category(category.id) {
                                selectedFilter = .all
                            }
                            onDeleteCategory(category)
                        } label: {
                            Label("Xóa thể loại", systemImage: "trash")
                        }
                    }
                }

                Button(action: onAddCategory) {
                    Label("Thể loại", systemImage: "plus")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(DaBookPalette.secondaryText(colorScheme))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            Capsule()
                                .strokeBorder(DaBookPalette.shelfDivider(colorScheme), style: StrokeStyle(lineWidth: 1, dash: [4]))
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
        }
    }

    private func pillButton(
        title: String,
        icon: String,
        count: Int? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11.5))
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .medium))
                        .opacity(0.7)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .foregroundStyle(
                isSelected
                    ? (colorScheme == .dark ? Color.black : Color.white)
                    : DaBookPalette.primaryText(colorScheme)
            )
            .background(
                Capsule()
                    .fill(
                        isSelected
                            ? DaBookPalette.primaryText(colorScheme)
                            : DaBookPalette.secondarySurface(colorScheme)
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
