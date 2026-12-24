import Foundation
import SwiftData

/// The uses of the app Kole named (2026-12-23): college classes, HCS and other courses, and coaching.
enum CourseKind: String, CaseIterable, Identifiable {
    case college, course, coaching
    var id: String { rawValue }
    var title: String {
        switch self {
        case .college: return "College"
        case .course: return "Course"
        case .coaching: return "Coaching"
        }
    }
}

/// One section of a course, e.g. "2.1 Asking for help", and where it starts in the PDF.
struct CourseSection: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var number = ""
    var title = ""
    /// 1-based page where the section starts; 0 means not set.
    var page = 0
    /// Which of the course's PDFs it is in; empty means the first one.
    var bookId = ""
    var done = false

    var label: String { [number, title].filter { !$0.isEmpty }.joined(separator: " ") }
}

/// A course: a name, what it is about, its sections, and the PDFs that belong to it (`BookRecord.courseId`).
/// Courses are typed in by hand for now. The course package (one file from an author) will fill in this same record.
/// Lists are kept as plain strings so the store stays flat. Never name a property `hash` or `description`.
@Model
final class CourseRecord {
    @Attribute(.unique) var id: String
    var title: String
    var blurb: String
    var kindRaw: String
    /// An index into `BookCover.palette`.
    var colorIndex: Int
    /// One per line. The first is the shelf the course sits on in the Library.
    var domainsRaw: String
    /// One per line: what the learner will be able to do.
    var goalsRaw: String
    /// JSON of `[CourseSection]`, in order.
    var sectionsJSON: String
    var createdAt: Date

    init(title: String, kind: CourseKind) {
        self.id = "course." + UUID().uuidString
        self.title = title
        self.blurb = ""
        self.kindRaw = kind.rawValue
        self.colorIndex = 0
        self.domainsRaw = ""
        self.goalsRaw = ""
        self.sectionsJSON = ""
        self.createdAt = Date()
    }

    var kind: CourseKind { CourseKind(rawValue: kindRaw) ?? .course }
    var domains: [String] { CourseText.lines(domainsRaw) }
    var goals: [String] { CourseText.lines(goalsRaw) }
    var mainDomain: String { domains.first ?? "" }

    var sections: [CourseSection] {
        get { TakeJSON.decode([CourseSection].self, sectionsJSON) ?? [] }
        set { sectionsJSON = TakeJSON.encode(newValue) }
    }
}

enum CourseText {
    /// The non-empty lines of a text box, trimmed, without repeats (ignoring case).
    static func lines(_ raw: String) -> [String] {
        var seen = Set<String>()
        return raw.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    /// The section the learner is on: the first one not marked done.
    static func current(_ sections: [CourseSection]) -> CourseSection? { sections.first { !$0.done } }

    /// The pages a section covers: from its start page to just before the next section that starts later in the same PDF.
    /// Nil when it has no start page, so all of the PDF's thoughts count.
    static func pages(of section: CourseSection, in sections: [CourseSection], firstBook: String) -> Range<Int>? {
        guard section.page > 0 else { return nil }
        func book(_ s: CourseSection) -> String { s.bookId.isEmpty ? firstBook : s.bookId }
        let next = sections.filter { book($0) == book(section) && $0.page > section.page }.map(\.page).min()
        return section.page..<(next ?? Int.max)
    }

    static func progress(_ sections: [CourseSection]) -> Double {
        sections.isEmpty ? 0 : Double(sections.filter(\.done).count) / Double(sections.count)
    }
}
