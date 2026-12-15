import SwiftData
import SwiftUI

enum BookshelfSortOption: String, CaseIterable, Identifiable {
    case recent = "Mở gần đây"
    case added = "Mới thêm"
    case title = "Tên sách (A-Z)"
    case progress = "Tiến độ đọc"

    var id: String { rawValue }
}

struct BookshelfView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \Book.addedAt, order: .reverse) private var allBooks: [Book]
    @Query(sort: \BookCategory.sortOrder) private var categories: [BookCategory]

    @AppStorage("dabook.appTheme") private var appThemeRaw: String = AppColorTheme.system.rawValue

    @State private var selectedFilter: BookshelfFilter = .all
    @State private var sortOption: BookshelfSortOption = .recent
    @State private var searchText: String = ""
    @State private var isSearchVisible: Bool = false

    @State private var isFileImporterPresented: Bool = false
    @State private var isImportHubPresented: Bool = false
    @State private var isAddCategoryAlertPresented: Bool = false
    @State private var newCategoryName: String = ""

    @State private var activeBook: Book?
    @State private var bookForCategoryEdit: Book?
    @State private var statusBanner: String?

    private var currentTheme: AppColorTheme {
        AppColorTheme(rawValue: appThemeRaw) ?? .system
    }

    private var filteredBooks: [Book] {
        var list = allBooks

        switch selectedFilter {
        case .all:
            break
        case .reading:
            list = list.filter { $0.progress > 0 && $0.progress < 0.99 }
        case .uncategorized:
            list = list.filter { $0.categories.isEmpty }
        case .category(let catID):
            list = list.filter { book in book.categories.contains(where: { $0.id == catID }) }
        }

        let trimmedQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedQuery.isEmpty {
            list = list.filter {
                $0.title.localizedCaseInsensitiveContains(trimmedQuery) ||
                $0.author.localizedCaseInsensitiveContains(trimmedQuery) ||
                $0.format.displayName.localizedCaseInsensitiveContains(trimmedQuery)
            }
        }

        switch sortOption {
        case .recent:
            list.sort { ($0.lastOpenedAt ?? $0.addedAt) > ($1.lastOpenedAt ?? $1.addedAt) }
        case .added:
            list.sort { $0.addedAt > $1.addedAt }
        case .title:
            list.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .progress:
            list.sort { $0.progress > $1.progress }
        }
        return list
    }

    private let columns = [
        GridItem(.adaptive(minimum: 145, maximum: 190), spacing: 22, alignment: .top)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                DaBookPalette.background(colorScheme)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    headerBar

                    if isSearchVisible {
                        searchField
                    }

                    CategoryBarView(
                        categories: categories,
                        selectedFilter: $selectedFilter,
                        onAddCategory: {
                            newCategoryName = ""
                            isAddCategoryAlertPresented = true
                        },
                        onDeleteCategory: { cat in
                            modelContext.delete(cat)
                            try? modelContext.save()
                        }
                    )
                    .padding(.bottom, 6)

                    Divider()
                        .overlay(DaBookPalette.shelfDivider(colorScheme))

                    if let statusBanner {
                        Text(statusBanner)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(DaBookPalette.secondaryText(colorScheme))
                            .padding(.vertical, 6)
                            .transition(.opacity)
                    }

                    if filteredBooks.isEmpty {
                        emptyShelfView
                    } else {
                        ScrollView {
                            LazyVGrid(columns: columns, spacing: 28) {
                                ForEach(filteredBooks) { book in
                                    BookCardView(book: book)
                                        .contentShape(Rectangle())
                                        .onTapGesture {
                                            book.lastOpenedAt = Date()
                                            try? modelContext.save()
                                            activeBook = book
                                        }
                                        .contextMenu {
                                            Button {
                                                bookForCategoryEdit = book
                                            } label: {
                                                Label("Phân loại thể loại", systemImage: "tag")
                                            }
                                            Button {
                                                book.progress = 0
                                                book.lastPosition = nil
                                                try? modelContext.save()
                                            } label: {
                                                Label("Đặt lại tiến độ đọc", systemImage: "arrow.counterclockwise")
                                            }
                                            Divider()
                                            Button(role: .destructive) {
                                                LibraryImportService.shared.deleteBook(
                                                    book,
                                                    removeLocalFile: true,
                                                    in: modelContext
                                                )
                                            } label: {
                                                Label("Xóa sách", systemImage: "trash")
                                            }
                                        }
                                }
                            }
                            .padding(.horizontal, 24)
                            .padding(.vertical, 22)
                        }
                        .refreshable {
                            await scanFoldersWithFeedback()
                        }
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .fileImporter(
                isPresented: $isFileImporterPresented,
                allowedContentTypes: BookFormat.allowedContentTypes,
                allowsMultipleSelection: true
            ) { result in
                if case .success(let urls) = result {
                    let selectedCategoryName: String?
                    if case .category(let id) = selectedFilter {
                        selectedCategoryName = categories.first(where: { $0.id == id })?.name
                    } else {
                        selectedCategoryName = nil
                    }
                    let count = LibraryImportService.shared.importPickedFiles(
                        urls,
                        into: modelContext,
                        categoryName: selectedCategoryName
                    )
                    showBanner(count > 0 ? "Đã thêm \(count) cuốn sách vào kệ." : "Không có sách mới (có thể đã tồn tại).")
                }
            }
            .sheet(isPresented: $isImportHubPresented) {
                ImportHubView(onImported: { count in
                    if count > 0 {
                        showBanner("Đã đồng bộ \(count) cuốn sách mới.")
                    }
                })
            }
            .sheet(item: $bookForCategoryEdit) { book in
                BookCategoryAssignSheet(book: book, allCategories: categories)
            }
            .fullScreenCover(item: $activeBook) { book in
                ReaderContainerView(book: book)
            }
            .alert("Tạo thể loại mới", isPresented: $isAddCategoryAlertPresented) {
                TextField("Ví dụ: Tiểu thuyết, Khoa học, Manga...", text: $newCategoryName)
                Button("Hủy", role: .cancel) {}
                Button("Tạo") {
                    let trimmed = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    _ = LibraryImportService.shared.findOrCreateCategory(
                        named: trimmed,
                        isAuto: false,
                        in: modelContext
                    )
                    try? modelContext.save()
                }
            }
            .task {
                // Ensure default Documents/Books directory exists & auto-scan on launch
                _ = LibraryImportService.shared.managedBooksDirectory
                let count = FolderWatcherService.shared.scanAllFolders(in: modelContext)
                if count > 0 {
                    showBanner("Tự động nhập \(count) sách mới từ thư mục.")
                }
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("DaBook")
                    .font(.system(size: 26, weight: .bold, design: .serif))
                    .foregroundStyle(DaBookPalette.primaryText(colorScheme))
                Text("\(allBooks.count) cuốn sách")
                    .font(.system(size: 12))
                    .foregroundStyle(DaBookPalette.secondaryText(colorScheme))
            }

            Spacer()

            // Search toggle
            iconButton(systemName: isSearchVisible ? "xmark" : "magnifyingglass") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isSearchVisible.toggle()
                    if !isSearchVisible { searchText = "" }
                }
            }

            // Sort menu
            Menu {
                ForEach(BookshelfSortOption.allCases) { option in
                    Button {
                        sortOption = option
                    } label: {
                        HStack {
                            Text(option.rawValue)
                            if sortOption == option {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(DaBookPalette.primaryText(colorScheme))
                    .frame(width: 36, height: 36)
                    .background(DaBookPalette.secondarySurface(colorScheme), in: Circle())
            }

            // Theme toggle (System -> Light -> Dark)
            iconButton(systemName: currentTheme.iconName) {
                appThemeRaw = currentTheme.next.rawValue
                showBanner("Giao diện: \(currentTheme.next.title)")
            }

            // Folder & Cloud Sync Hub
            iconButton(systemName: "folder.badge.gearshape") {
                isImportHubPresented = true
            }

            // Primary "+" import button
            Button {
                isFileImporterPresented = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                    .frame(width: 38, height: 38)
                    .background(DaBookPalette.primaryText(colorScheme), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Thêm sách")
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(DaBookPalette.secondaryText(colorScheme))
            TextField("Tìm tên sách, tác giả, định dạng...", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(DaBookPalette.secondaryText(colorScheme))
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(DaBookPalette.secondarySurface(colorScheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 22)
        .padding(.bottom, 8)
    }

    private var emptyShelfView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "books.vertical")
                .font(.system(size: 48, weight: .thin))
                .foregroundStyle(DaBookPalette.secondaryText(colorScheme))

            Text(allBooks.isEmpty ? "Kệ sách DaBook đang trống" : "Không tìm thấy sách phù hợp")
                .font(.system(size: 19, weight: .semibold, design: .serif))
                .foregroundStyle(DaBookPalette.primaryText(colorScheme))

            Text("Nhấn dấu + để thêm ebook, chép file vào thư mục Tệp → DaBook,\nhoặc kết nối thư mục / đám mây WebDAV.")
                .font(.system(size: 14))
                .foregroundStyle(DaBookPalette.secondaryText(colorScheme))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            HStack(spacing: 12) {
                Button {
                    isFileImporterPresented = true
                } label: {
                    Label("Thêm sách (+)", systemImage: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                        .background(DaBookPalette.primaryText(colorScheme), in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    isImportHubPresented = true
                } label: {
                    Label("Thư mục & Đám mây", systemImage: "folder")
                        .font(.system(size: 14, weight: .medium))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .foregroundStyle(DaBookPalette.primaryText(colorScheme))
                        .background(DaBookPalette.secondarySurface(colorScheme), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)

            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func iconButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(DaBookPalette.primaryText(colorScheme))
                .frame(width: 36, height: 36)
                .background(DaBookPalette.secondarySurface(colorScheme), in: Circle())
        }
        .buttonStyle(.plain)
    }

    private func scanFoldersWithFeedback() async {
        let count = FolderWatcherService.shared.scanAllFolders(in: modelContext)
        showBanner(count > 0 ? "Tìm thấy \(count) sách mới." : "Thư viện đã được cập nhật.")
    }

    private func showBanner(_ message: String) {
        withAnimation { statusBanner = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            withAnimation {
                if statusBanner == message { statusBanner = nil }
            }
        }
    }
}

struct BookCategoryAssignSheet: View {
    let book: Book
    let allCategories: [BookCategory]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Chọn thể loại cho \"\(book.title)\"") {
                    ForEach(allCategories) { category in
                        let isAssigned = book.categories.contains(where: { $0.id == category.id })
                        Button {
                            if isAssigned {
                                book.categories.removeAll(where: { $0.id == category.id })
                            } else {
                                book.categories.append(category)
                            }
                            try? modelContext.save()
                        } label: {
                            HStack {
                                Label(category.name, systemImage: category.isAutoFromFolder ? "folder" : "tag")
                                    .foregroundStyle(.primary)
                                Spacer()
                                if isAssigned {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                }

                Section("Tạo & gán thể loại mới") {
                    HStack {
                        TextField("Tên thể loại...", text: $newName)
                        Button("Thêm") {
                            let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            let cat = LibraryImportService.shared.findOrCreateCategory(
                                named: trimmed,
                                isAuto: false,
                                in: modelContext
                            )
                            if !book.categories.contains(where: { $0.id == cat.id }) {
                                book.categories.append(cat)
                            }
                            try? modelContext.save()
                            newName = ""
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .navigationTitle("Phân loại sách")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}
