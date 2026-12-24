import Foundation
import PDFKit
import SwiftData

enum PDFStoreError: LocalizedError {
    case unreadable, sampleMissing
    var errorDescription: String? {
        switch self {
        case .unreadable: return "That file isn't a PDF this iPad can read."
        case .sampleMissing: return "The sample PDF isn't in the app bundle."
        }
    }
}

/// PDFs are copied into the app's own Documents/Books folder. The app keeps only the file and
/// searches its page text when it needs a page: no graph is ever derived from it (I-4).
enum PDFStore {
    static let sampleName = "5EMethodConversation"
    static let sampleTitle = "Personal Case Prescriptive Reframe"

    static var booksDir: URL {
        let dir = URL.documentsDirectory.appending(path: "Books", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func url(for fileName: String) -> URL {
        booksDir.appending(path: fileName)
    }

    static func document(for book: BookRecord) -> PDFDocument? {
        PDFDocument(url: url(for: book.fileName))
    }

    @discardableResult
    static func importPDF(from source: URL, context: ModelContext) throws -> BookRecord {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let fallbackTitle = source.deletingPathExtension().lastPathComponent
        return try add(copyFrom: source, fallbackTitle: fallbackTitle, context: context)
    }

    @discardableResult
    static func addSample(context: ModelContext) throws -> BookRecord {
        let bundled = Bundle.main.url(forResource: sampleName, withExtension: "pdf")
            ?? Bundle.main.url(forResource: sampleName, withExtension: "pdf", subdirectory: "Resources")
        guard let src = bundled else { throw PDFStoreError.sampleMissing }
        return try add(copyFrom: src, fallbackTitle: "\(sampleTitle) (5-E)", context: context)
    }

    private static func add(copyFrom source: URL, fallbackTitle: String, context: ModelContext) throws -> BookRecord {
        let fileName = UUID().uuidString + ".pdf"
        let dest = url(for: fileName)
        try FileManager.default.copyItem(at: source, to: dest)
        guard let doc = PDFDocument(url: dest) else {
            try? FileManager.default.removeItem(at: dest)
            throw PDFStoreError.unreadable
        }
        var title = fallbackTitle
        if let t = doc.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String,
           !t.trimmingCharacters(in: .whitespaces).isEmpty,
           t != sampleName {
            title = t
        }
        let book = BookRecord(title: title, fileName: fileName, pageCount: doc.pageCount)
        context.insert(book)
        try? context.save()
        EventLog.append("book_imported", detail: title, bookId: book.id, in: context)
        return book
    }

    static func delete(_ book: BookRecord, context: ModelContext) {
        try? context.save()
        try? FileManager.default.removeItem(at: url(for: book.fileName))
        let bid = book.id
        for c in (try? context.fetch(FetchDescriptor<CardRecord>())) ?? [] where c.bookId == bid { context.delete(c) }
        for a in (try? context.fetch(FetchDescriptor<ArrowRecord>())) ?? [] where a.bookId == bid { context.delete(a) }
        context.delete(book)
        try? context.save()
    }
}
