import SwiftData
import SwiftUI

struct WebDAVBrowserView: View {
    let source: CloudSource
    let currentPath: String
    let onImported: (Int) -> Void

    @Environment(\.modelContext) private var modelContext

    @State private var items: [CloudFileItem] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var downloadingIDs: Set<String> = []
    @State private var importedIDs: Set<String> = []

    private var client: WebDAVClient? {
        guard let url = URL(string: source.baseURL) else { return nil }
        let password = KeychainHelper.load(account: source.id.uuidString) ?? ""
        return WebDAVClient(baseURL: url, username: source.username, password: password)
    }

    private var currentFolderCategoryName: String? {
        let last = (currentPath as NSString).lastPathComponent
        return (last.isEmpty || last == "/") ? nil : last
    }

    var body: some View {
        List {
            if isLoading {
                HStack {
                    ProgressView()
                    Text("Đang tải danh sách...")
                        .foregroundStyle(.secondary)
                }
            } else if let errorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Không thể kết nối WebDAV")
                        .font(.headline)
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Thử lại") {
                        Task { await loadItems() }
                    }
                }
            } else if items.isEmpty {
                Text("Thư mục trống.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(items) { item in
                    if item.isDirectory {
                        NavigationLink {
                            WebDAVBrowserView(
                                source: source,
                                currentPath: item.path,
                                onImported: onImported
                            )
                        } label: {
                            Label(item.name, systemImage: "folder.fill")
                        }
                    } else if let format = item.bookFormat {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name)
                                    .lineLimit(2)
                                HStack(spacing: 8) {
                                    Text(format.displayName)
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(.secondary.opacity(0.15), in: Capsule())
                                    if item.size > 0 {
                                        Text(ByteCountFormatter.string(fromByteCount: item.size, countStyle: .file))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            Spacer()
                            if downloadingIDs.contains(item.id) {
                                ProgressView()
                            } else if importedIDs.contains(item.id) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            } else {
                                Button("Tải về") {
                                    Task { await downloadAndImport(item) }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(currentFolderCategoryName ?? source.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadItems()
        }
    }

    private func loadItems() async {
        guard let client else {
            errorMessage = "URL máy chủ không hợp lệ."
            return
        }
        isLoading = true
        errorMessage = nil
        do {
            items = try await client.listItems(at: currentPath)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func downloadAndImport(_ item: CloudFileItem) async {
        guard let client else { return }
        downloadingIDs.insert(item.id)
        defer { downloadingIDs.remove(item.id) }

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + "_" + item.name)
        do {
            _ = try await client.downloadFile(item, to: tempURL)
            let count = LibraryImportService.shared.importPickedFiles(
                [tempURL],
                into: modelContext,
                categoryName: currentFolderCategoryName
            )
            try? FileManager.default.removeItem(at: tempURL)
            importedIDs.insert(item.id)
            if count > 0 {
                onImported(count)
            }
        } catch {
            errorMessage = "Lỗi tải file: \(error.localizedDescription)"
        }
    }
}
