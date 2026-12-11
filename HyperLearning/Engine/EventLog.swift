import Foundation
import SwiftData
import CryptoKit

/// Append-only, hash-chained event log (spec principle 6 and I-8).
enum EventLog {
    /// The chain head (last seq and hash), kept in memory so appending never has to fetch.
    /// Fetching inside SwiftData while the context holds unsaved inserts crashed (SIGABRT) on Add card.
    private nonisolated(unsafe) static var head: (seq: Int, hash: String)?

    /// Reads the chain head once. Call it when nothing is pending (app start, opening a book).
    static func prime(_ context: ModelContext) {
        guard head == nil else { return }
        try? context.save()
        var d = FetchDescriptor<EventRecord>(sortBy: [SortDescriptor(\.seq, order: .reverse)])
        d.fetchLimit = 1
        let last = (try? context.fetch(d))?.first
        head = (last?.seq ?? 0, last?.chainHash ?? "genesis")
    }

    static func append(_ type: String, detail: String, bookId: String, in context: ModelContext) {
        if head == nil { prime(context) }
        let seq = (head?.seq ?? 0) + 1
        let prev = head?.hash ?? "genesis"
        let at = Date()
        let h = hash(prev: prev, seq: seq, type: type, detail: detail, bookId: bookId, at: at)
        context.insert(EventRecord(seq: seq, bookId: bookId, type: type, detail: detail,
                                   at: at, prevHash: prev, chainHash: h))
        head = (seq, h)
        try? context.save()
    }

    static func hash(prev: String, seq: Int, type: String, detail: String, bookId: String, at: Date) -> String {
        let s = "\(prev)|\(seq)|\(type)|\(bookId)|\(detail)|\(Int(at.timeIntervalSince1970 * 1000))"
        return SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Returns the first event whose hash doesn't check out, or nil if the chain is intact.
    /// Works on events already loaded (e.g. by @Query), so it never fetches during a view update.
    static func verify(_ events: [EventRecord]) -> Int? {
        var prev = "genesis"
        for e in events.sorted(by: { $0.seq < $1.seq }) {
            let h = hash(prev: prev, seq: e.seq, type: e.type, detail: e.detail, bookId: e.bookId, at: e.at)
            if e.prevHash != prev || e.chainHash != h { return e.seq }
            prev = e.chainHash
        }
        return nil
    }
}
