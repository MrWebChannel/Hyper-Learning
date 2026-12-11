import Foundation
import PDFKit

struct PageHit {
    let page: Int          // 1-based
    let snippet: String
    let score: Int
}

/// Finds the page that speaks to a set of cards, by keyword (spec guess 4: keywords as the fallback;
/// on-device embeddings can come later). It only finds and shows pages. The learner judges what they mean.
enum PageFinder {
    static let stopwords: Set<String> = [
        "the", "and", "for", "that", "this", "with", "from", "they", "them", "their", "there", "what",
        "when", "which", "who", "why", "how", "does", "doesn", "into", "about", "your", "you", "are",
        "was", "were", "will", "would", "could", "should", "have", "has", "had", "not", "but", "its",
        "more", "less", "than", "then", "can", "our", "out", "goes", "going", "nova", "happens"
    ]

    /// Lowercased words of 3+ letters, minus stopwords, cut to a 6-letter stem.
    static func keywords(_ texts: [String]) -> [String] {
        var out: [String] = []
        for t in texts {
            let words = t.lowercased().split { !$0.isLetter }.map(String.init)
            for w in words where w.count >= 3 && !stopwords.contains(w) {
                let stem = String(w.prefix(6))
                if !out.contains(stem) { out.append(stem) }
            }
        }
        return out
    }

    static func search(_ doc: PDFDocument?, texts: [String]) -> PageHit? {
        guard let doc else { return nil }
        let keys = keywords(texts)
        guard !keys.isEmpty else { return nil }
        var best: PageHit?
        for i in 0..<doc.pageCount {
            guard let text = doc.page(at: i)?.string, !text.isEmpty else { continue }
            let lower = text.lowercased()
            var score = 0
            var distinct = 0
            for k in keys {
                let n = lower.components(separatedBy: k).count - 1
                if n > 0 { distinct += 1; score += n }
            }
            score += distinct * 5      // a page that touches several cards beats one that repeats one word
            if score > (best?.score ?? 0) {
                best = PageHit(page: i + 1, snippet: snippet(text, keys: keys), score: score)
            }
        }
        return best
    }

    static func snippet(_ text: String, keys: [String]) -> String {
        for k in keys {
            if let r = text.range(of: k, options: .caseInsensitive) {
                let lo = text.index(r.lowerBound, offsetBy: -90, limitedBy: text.startIndex) ?? text.startIndex
                let hi = text.index(r.upperBound, offsetBy: 110, limitedBy: text.endIndex) ?? text.endIndex
                let s = text[lo..<hi].replacingOccurrences(of: "\n", with: " ")
                return "…" + s.trimmingCharacters(in: .whitespaces) + "…"
            }
        }
        return ""
    }
}
