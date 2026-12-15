import SwiftData
import XCTest
@testable import DaBook

final class DaBookTests: XCTestCase {

    // MARK: - BookFormat Tests

    func testAllSupportedBookFormatsDetection() {
        let cases: [(String, BookFormat)] = [
            ("book.pdf", .pdf),
            ("novel.EPUB", .epub),
            ("kindle.mobi", .mobi),
            ("legacy.prc", .prc),
            ("amazon.azw", .azw),
            ("amazon.AZW3", .azw3),
            ("format.kf8", .kf8),
            ("russian.fb2", .fb2),
            ("archive.fb2.zip", .fb2),
            ("manga.cbz", .cbz),
            ("comic.cbr", .cbr),
            ("tarcomic.cbt", .cbt),
            ("scan.djvu", .djvu),
            ("scan2.djv", .djvu),
            ("notes.txt", .txt),
            ("guide.md", .md),
            ("guide2.markdown", .md),
            ("doc.rtf", .rtf),
            ("page.html", .html),
            ("page2.htm", .html),
            ("report.docx", .docx)
        ]

        for (filename, expected) in cases {
            let url = URL(fileURLWithPath: "/tmp/\(filename)")
            XCTAssertEqual(BookFormat.from(url: url), expected, "Failed for \(filename)")
        }

        XCTAssertNil(BookFormat.from(url: URL(fileURLWithPath: "/tmp/image.png")))
    }

    // MARK: - Folder-to-Category Mapping Tests

    @MainActor
    func testInferCategoryNameFromSubfolder() {
        let root = URL(fileURLWithPath: "/Users/ipad/Documents")
        let nested = URL(fileURLWithPath: "/Users/ipad/Documents/Khoa Hoc/Dune.epub")
        let deeplyNested = URL(fileURLWithPath: "/Users/ipad/Documents/Manga/One Piece/Vol1.cbz")
        let managed = URL(fileURLWithPath: "/Users/ipad/Documents/Books/DirectImport.pdf")
        let topLevel = URL(fileURLWithPath: "/Users/ipad/Documents/RootBook.pdf")

        XCTAssertEqual(LibraryImportService.inferCategoryName(fileURL: nested, rootURL: root), "Khoa Hoc")
        XCTAssertEqual(LibraryImportService.inferCategoryName(fileURL: deeplyNested, rootURL: root), "Manga")
        XCTAssertNil(LibraryImportService.inferCategoryName(fileURL: managed, rootURL: root))
        XCTAssertNil(LibraryImportService.inferCategoryName(fileURL: topLevel, rootURL: root))
    }

    // MARK: - Comic Natural Sorting & Filtering Tests

    func testComicNaturalSortingAndHiddenFiltering() {
        XCTAssertTrue(ComicArchiveService.isImagePath("chapter1/page01.jpg"))
        XCTAssertFalse(ComicArchiveService.isImagePath("__MACOSX/._page01.jpg"))
        XCTAssertFalse(ComicArchiveService.isImagePath(".DS_Store"))
        XCTAssertFalse(ComicArchiveService.isImagePath("readme.txt"))

        let unsorted = [
            ComicPageEntry(path: "page10.jpg"),
            ComicPageEntry(path: "page2.jpg"),
            ComicPageEntry(path: "page1.jpg")
        ]
        let sorted = ComicArchiveService.naturalSort(unsorted)
        XCTAssertEqual(sorted.map(\.path), ["page1.jpg", "page2.jpg", "page10.jpg"])
    }

    // MARK: - WebDAV XML Parser Tests

    func testWebDAVXMLParserExtractsFoldersAndBooks() {
        let xml = """
        <?xml version="1.0" encoding="utf-8"?>
        <D:multistatus xmlns:D="DAV:">
          <D:response>
            <D:href>/dav/books/</D:href>
            <D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat>
          </D:response>
          <D:response>
            <D:href>/dav/books/Dune.epub</D:href>
            <D:propstat><D:prop><D:displayname>Dune.epub</D:displayname><D:getcontentlength>102400</D:getcontentlength><D:resourcetype/></D:prop></D:propstat>
          </D:response>
          <D:response>
            <D:href>/dav/books/SciFi/</D:href>
            <D:propstat><D:prop><D:displayname>SciFi</D:displayname><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat>
          </D:response>
        </D:multistatus>
        """
        let items = WebDAVXMLParser.parse(data: Data(xml.utf8), requestedPath: "/dav/books")
        XCTAssertEqual(items.count, 2)
        XCTAssertTrue(items[0].isDirectory)
        XCTAssertEqual(items[0].name, "SciFi")
        XCTAssertFalse(items[1].isDirectory)
        XCTAssertEqual(items[1].name, "Dune.epub")
        XCTAssertEqual(items[1].size, 102400)
        XCTAssertEqual(items[1].bookFormat, .epub)
    }

    // MARK: - Reflowable Converter Tests

    func testPlainTextAndMarkdownConversion() {
        let textHTML = ReflowableConverter.plainTextToHTML("Chương 1: Khởi đầu\n\nXin chào DaBook.")
        XCTAssertTrue(textHTML.contains("<h2>Chương 1: Khởi đầu</h2>"))
        XCTAssertTrue(textHTML.contains("<p>Xin chào DaBook.</p>"))

        let mdHTML = ReflowableConverter.markdownToHTML("# Tiêu đề\n\nĐoạn **in đậm** và *nghiêng*.")
        XCTAssertTrue(mdHTML.contains("<h1>Tiêu đề</h1>"))
        XCTAssertTrue(mdHTML.contains("<strong>in đậm</strong>"))
        XCTAssertTrue(mdHTML.contains("<em>nghiêng</em>"))
    }

    // MARK: - SwiftData Progress & Bookmark Tests

    @MainActor
    func testSwiftDataBookProgressAndBookmarks() throws {
        let schema = Schema([Book.self, BookCategory.self, Bookmark.self, WatchedFolder.self, CloudSource.self])
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = container.mainContext

        let category = BookCategory(name: "Kinh Tế", isAutoFromFolder: false)
        let book = Book(
            title: "Nhà Đầu Tư Thông Minh",
            author: "Benjamin Graham",
            format: .epub,
            filePath: "Books/investor.epub",
            fileHash: "abc123",
            progress: 0.42,
            lastPosition: "epubcfi(/6/8!/4/2)",
            categories: [category]
        )
        context.insert(category)
        context.insert(book)

        let bm = Bookmark(location: "epubcfi(/6/8!/4/2)", label: "Chương 4", note: "Đoạn hay", book: book)
        context.insert(bm)
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<Book>())
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched[0].progressPercentage, 42)
        XCTAssertEqual(fetched[0].categories.first?.name, "Kinh Tế")
        XCTAssertEqual(fetched[0].bookmarks.count, 1)
        XCTAssertEqual(fetched[0].bookmarks.first?.label, "Chương 4")
    }
}
