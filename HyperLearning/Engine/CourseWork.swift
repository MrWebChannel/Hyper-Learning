import Foundation

/// The learner's work on one section of a course. The course page and the Office's Mastery tab both read it from here.
struct CourseWork {
    /// The course's PDFs, first one first.
    let books: [BookRecord]
    let cards: [CardRecord]
    let arrows: [ArrowRecord]
    let takes: [TakeRecord]
    /// Times Zu-zu was tested on a PDF's graph.
    let tests: (String) -> Int

    func book(of s: CourseSection) -> BookRecord? { books.first { $0.id == s.bookId } ?? books.first }

    /// The thoughts from the section's own pages.
    func thoughts(on s: CourseSection, in sections: [CourseSection]) -> [CardRecord] {
        guard let b = book(of: s) else { return [] }
        let pages = CourseText.pages(of: s, in: sections, firstBook: books.first?.id ?? "")
        return cards.filter { $0.bookId == b.id && (pages?.contains($0.page) ?? true) }
    }

    /// Tests and takes belong to the whole PDF.
    func progress(on s: CourseSection, in sections: [CourseSection]) -> StepProgress {
        guard let b = book(of: s) else { return StepProgress() }
        let mine = thoughts(on: s, in: sections)
        let ids = Set(mine.map(\.id))
        return StepProgress(thoughts: mine.count,
                            connections: arrows.filter { ids.contains($0.fromCardId) || ids.contains($0.toCardId) }.count,
                            tests: tests(b.id), takes: takes.filter { $0.bookId == b.id }.count)
    }
}
