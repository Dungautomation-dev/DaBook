import SwiftData
import SwiftUI

struct TOCSheetView: View {
    let items: [TOCItem]
    let onSelect: (TOCItem) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView(
                        "Không có mục lục",
                        systemImage: "list.bullet.rectangle",
                        description: Text("Cuốn sách này không chứa dữ liệu mục lục.")
                    )
                } else {
                    List(items) { item in
                        Button {
                            onSelect(item)
                            dismiss()
                        } label: {
                            Text(item.label)
                                .font(.system(size: item.level == 0 ? 15 : 14, weight: item.level == 0 ? .medium : .regular))
                                .foregroundStyle(.primary)
                                .padding(.leading, CGFloat(min(item.level, 4) * 16))
                                .lineLimit(2)
                        }
                    }
                }
            }
            .navigationTitle("Mục lục")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

struct SearchSheetView: View {
    @ObservedObject var controller: ReaderController
    let onSelect: (SearchResultItem) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Nhập từ khóa cần tìm trong sách...", text: $query)
                        .textFieldStyle(.plain)
                        .submitLabel(.search)
                        .onSubmit { controller.search(query) }
                    if !query.isEmpty {
                        Button("Tìm") { controller.search(query) }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                }
                .padding(12)
                .background(.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                .padding()

                if controller.isSearching {
                    Spacer()
                    ProgressView("Đang tìm kiếm...")
                    Spacer()
                } else if controller.searchResults.isEmpty {
                    ContentUnavailableView(
                        "Tìm kiếm trong sách",
                        systemImage: "doc.text.magnifyingglass",
                        description: Text("Nhập từ khóa và nhấn Tìm để tra cứu nhanh.")
                    )
                } else {
                    List(controller.searchResults) { result in
                        Button {
                            onSelect(result)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                if !result.label.isEmpty {
                                    Text(result.label)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                                Text(result.excerpt)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(3)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .navigationTitle("Tìm kiếm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

struct BookmarksSheetView: View {
    let book: Book
    let currentLocation: String
    let currentLabel: String
    let onSelect: (Bookmark) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var noteText = ""

    private var sortedBookmarks: [Bookmark] {
        book.bookmarks.sorted { $0.createdAt > $1.createdAt }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Đánh dấu vị trí hiện tại") {
                    TextField("Ghi chú ngắn (tùy chọn)...", text: $noteText)
                    Button {
                        let bm = Bookmark(
                            location: currentLocation,
                            label: currentLabel.isEmpty ? "Vị trí \(book.progressPercentage)%" : currentLabel,
                            note: noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : noteText,
                            book: book
                        )
                        modelContext.insert(bm)
                        try? modelContext.save()
                        noteText = ""
                    } label: {
                        Label("Lưu Bookmark tại \(currentLabel.isEmpty ? "\(book.progressPercentage)%" : currentLabel)", systemImage: "bookmark.fill")
                    }
                }

                Section("Danh sách Bookmark (\(sortedBookmarks.count))") {
                    if sortedBookmarks.isEmpty {
                        Text("Chưa có trang nào được đánh dấu.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(sortedBookmarks) { bm in
                            Button {
                                onSelect(bm)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(bm.label)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    if let note = bm.note, !note.isEmpty {
                                        Text(note)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                    Text(bm.createdAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                        .onDelete { indices in
                            for idx in indices {
                                modelContext.delete(sortedBookmarks[idx])
                            }
                            try? modelContext.save()
                        }
                    }
                }
            }
            .navigationTitle("Bookmark")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

struct ReaderSettingsPopover: View {
    let format: BookFormat
    @ObservedObject var controller: ReaderController

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Nền đọc")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker("Nền đọc", selection: Binding(
                    get: { controller.readerTheme },
                    set: { controller.applyStyle(theme: $0) }
                )) {
                    ForEach(ReaderTheme.allCases) { theme in
                        Text(theme.title).tag(theme)
                    }
                }
                .pickerStyle(.segmented)
            }

            if format.engineKind == .foliate || format.engineKind == .reflowableDocument {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Cỡ chữ")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(controller.fontSize) pt")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 12) {
                        Button {
                            controller.applyStyle(fontSize: controller.fontSize - 2)
                        } label: {
                            Text("A-")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            controller.applyStyle(fontSize: controller.fontSize + 2)
                        } label: {
                            Text("A+")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }

            if format.engineKind == .comic {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Chế độ đọc truyện")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Picker("Chế độ đọc", selection: $controller.comicDirection) {
                        ForEach(ComicReadingDirection.allCases) { dir in
                            Text(dir.title).tag(dir)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }
        }
        .padding(18)
        .frame(width: 280)
    }
}
