import SwiftData
import SwiftUI

@main
struct DaBookApp: App {
    @AppStorage("dabook.appTheme") private var appThemeRaw: String = AppColorTheme.system.rawValue

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Book.self,
            BookCategory.self,
            Bookmark.self,
            WatchedFolder.self,
            CloudSource.self
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Could not initialize DaBook ModelContainer: \(error)")
        }
    }()

    private var currentTheme: AppColorTheme {
        AppColorTheme(rawValue: appThemeRaw) ?? .system
    }

    var body: some Scene {
        WindowGroup {
            BookshelfView()
                .preferredColorScheme(currentTheme.colorScheme)
                .onOpenURL { url in
                    let context = sharedModelContainer.mainContext
                    LibraryImportService.shared.importPickedFiles([url], into: context)
                }
        }
        .modelContainer(sharedModelContainer)
    }
}
