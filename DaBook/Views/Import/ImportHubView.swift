import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ImportHubView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \WatchedFolder.addedAt, order: .reverse) private var watchedFolders: [WatchedFolder]
    @Query(sort: \CloudSource.createdAt, order: .reverse) private var cloudSources: [CloudSource]

    let onImported: (Int) -> Void

    @State private var selectedTab = 0
    @State private var isPickingFolder = false
    @State private var isAddingWebDAV = false
    @State private var scanMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Nguồn sách", selection: $selectedTab) {
                    Text("Thư mục theo dõi").tag(0)
                    Text("Kho Đám mây").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)

                if selectedTab == 0 {
                    foldersTab
                } else {
                    cloudTab
                }
            }
            .navigationTitle("Nguồn nhập & Đồng bộ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $isPickingFolder,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let folderURL = urls.first {
                    do {
                        _ = try FolderWatcherService.shared.addWatchedFolder(url: folderURL, in: modelContext)
                        let count = FolderWatcherService.shared.scanAllFolders(in: modelContext)
                        scanMessage = "Đã thêm thư mục \"\(folderURL.lastPathComponent)\" và nhập \(count) sách."
                        onImported(count)
                    } catch {
                        scanMessage = "Không thể lưu quyền truy cập thư mục: \(error.localizedDescription)"
                    }
                }
            }
            .sheet(isPresented: $isAddingWebDAV) {
                AddWebDAVSourceSheet()
            }
        }
    }

    private var foldersTab: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Tệp (Files) → Trên iPad của tôi → DaBook", systemImage: "folder.fill")
                        .font(.headline)
                    Text("Bất kỳ file ebook nào bạn copy vào thư mục này sẽ tự xuất hiện trên kệ. Nếu tạo thư mục con (ví dụ: Khoa Học, Manga), DaBook sẽ tự chia thể loại tương ứng.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)

                Button {
                    let count = FolderWatcherService.shared.scanAllFolders(in: modelContext)
                    scanMessage = count > 0 ? "Tìm thấy \(count) cuốn sách mới." : "Tất cả thư mục đã được đồng bộ."
                    onImported(count)
                } label: {
                    Label("Quét lại tất cả thư mục ngay", systemImage: "arrow.clockwise")
                }

                if let scanMessage {
                    Text(scanMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Thư mục mặc định")
            }

            Section {
                if watchedFolders.isEmpty {
                    Text("Chưa có thư mục tùy chọn nào. Bạn có thể chọn thư mục trên iPad, iCloud Drive, OneDrive hoặc Google Drive (qua ứng dụng Tệp).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(watchedFolders) { folder in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Label(folder.name, systemImage: "folder.badge.plus")
                                    .font(.body)
                                if let last = folder.lastScannedAt {
                                    Text("Quét gần nhất: \(last.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                        }
                    }
                    .onDelete { indices in
                        for idx in indices {
                            modelContext.delete(watchedFolders[idx])
                        }
                        try? modelContext.save()
                    }
                }

                Button {
                    isPickingFolder = true
                } label: {
                    Label("Chọn thêm thư mục tùy chọn...", systemImage: "plus.circle")
                }
            } header: {
                Text("Thư mục người dùng tùy chọn")
            }
        }
    }

    private var cloudTab: some View {
        List {
            Section {
                if cloudSources.isEmpty {
                    Text("Thêm máy chủ WebDAV (Nextcloud, Synology NAS, Calibre-Web, Koofr...) để duyệt và tải sách trực tiếp về kệ.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(cloudSources) { source in
                        NavigationLink {
                            WebDAVBrowserView(source: source, currentPath: "", onImported: onImported)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: source.type.systemImage)
                                    .font(.title3)
                                    .foregroundStyle(.tint)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(source.name)
                                        .font(.headline)
                                    Text(source.baseURL)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                    .onDelete { indices in
                        for idx in indices {
                            let src = cloudSources[idx]
                            KeychainHelper.delete(account: src.id.uuidString)
                            modelContext.delete(src)
                        }
                        try? modelContext.save()
                    }
                }

                Button {
                    isAddingWebDAV = true
                } label: {
                    Label("Thêm kết nối WebDAV", systemImage: "plus.circle")
                }
            } header: {
                Text("Máy chủ WebDAV")
            }

            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Google Drive & OneDrive", systemImage: "cloud")
                        .font(.subheadline.weight(.semibold))
                    Text("Mẹo nhanh trên iPadOS: Nếu iPad đã cài sẵn ứng dụng Google Drive hoặc OneDrive, bạn có thể nhấn \"Chọn thêm thư mục tùy chọn\" ở tab Thư mục theo dõi (hoặc nhấn dấu + ở kệ sách) để duyệt và nhập sách trực tiếp ngay lập tức.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } header: {
                Text("Dịch vụ đám mây khác")
            }
        }
    }
}

struct AddWebDAVSourceSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var urlString = "https://"
    @State private var username = ""
    @State private var password = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin máy chủ WebDAV") {
                    TextField("Tên hiển thị (ví dụ: Kho sách NAS)", text: $name)
                    TextField("URL WebDAV (https://...)", text: $urlString)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Tài khoản (tùy chọn)", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Mật khẩu (lưu an toàn trong Keychain)", text: $password)
                }
            }
            .navigationTitle("Thêm WebDAV")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        let source = CloudSource(
                            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "WebDAV" : name,
                            type: .webdav,
                            baseURL: urlString.trimmingCharacters(in: .whitespacesAndNewlines),
                            username: username.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                        modelContext.insert(source)
                        if !password.isEmpty {
                            KeychainHelper.save(password: password, account: source.id.uuidString)
                        }
                        try? modelContext.save()
                        dismiss()
                    }
                    .disabled(URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)) == nil)
                }
            }
        }
    }
}
