import Foundation
import SwiftData
import CryptoKit

/// Append-only, hash-chained event log (spec principle 6 and I-8).
enum EventLog {
    static func append(_ type: String, detail: String, bookId: String, in context: ModelContext) {
        var d = FetchDescriptor<EventRecord>(sortBy: [SortDescriptor(\.seq, order: .reverse)])
        d.fetchLimit = 1
        let last = (try? context.fetch(d))?.first
        let seq = (last?.seq ?? 0) + 1
        let prev = last?.hash ?? "genesis"
        let at = Date()
        let h = hash(prev: prev, seq: seq, type: type, detail: detail, bookId: bookId, at: at)
        context.insert(EventRecord(seq: seq, bookId: bookId, type: type, detail: detail,
                                   at: at, prevHash: prev, hash: h))
    }

    static func hash(prev: String, seq: Int, type: String, detail: String, bookId: String, at: Date) -> String {
        let s = "\(prev)|\(seq)|\(type)|\(bookId)|\(detail)|\(Int(at.timeIntervalSince1970 * 1000))"
        return SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Returns the first event whose hash doesn't check out, or nil if the chain is intact.
    static func verify(in context: ModelContext) -> Int? {
        let all = (try? context.fetch(FetchDescriptor<EventRecord>(sortBy: [SortDescriptor(\.seq)]))) ?? []
        var prev = "genesis"
        for e in all {
            let h = hash(prev: prev, seq: e.seq, type: e.type, detail: e.detail, bookId: e.bookId, at: e.at)
            if e.prevHash != prev || e.hash != h { return e.seq }
            prev = e.hash
        }
        return nil
    }

    static func count(in context: ModelContext) -> Int {
        (try? context.fetchCount(FetchDescriptor<EventRecord>())) ?? 0
    }
}
