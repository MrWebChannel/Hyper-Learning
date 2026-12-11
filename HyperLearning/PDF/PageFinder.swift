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

    /// Page text without running heads, bare page numbers or watermarks.
    static func cleanPage(_ raw: String) -> String {
        raw.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { line in
                let l = line.lowercased()
                if line.isEmpty || l.hasPrefix("running head") || l.contains("do not copy") { return false }
                if line.allSatisfy({ $0.isNumber || $0 == " " }) { return false }
                return true
            }
            .joined(separator: " ")
    }

    static func sentences(_ text: String) -> [String] {
        var out: [String] = []
        var current = ""
        for ch in text {
            current.append(ch)
            if ch == "." || ch == "?" || ch == "!" {
                let s = current.trimmingCharacters(in: .whitespaces)
                if !s.isEmpty { out.append(s) }
                current = ""
            }
        }
        let rest = current.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { out.append(rest) }
        return out
    }

    /// Picks the sentence on this page (or the next few, if this one is a title or reference page)
    /// that best speaks to a lens, by simple cue-word scoring. No AI needed.
    static func keySentence(_ doc: PDFDocument?, from page: Int, cues: [String]) -> (text: String, page: Int)? {
        guard let doc, doc.pageCount > 0, page >= 1, page <= doc.pageCount else { return nil }
        var fallback: (String, Int)?
        for p in page...min(doc.pageCount, page + 3) {
            guard let raw = doc.page(at: p - 1)?.string else { continue }
            let text = cleanPage(raw)
            if text.lowercased().hasPrefix("references") { continue }
            var best: (String, Int)?
            for s in sentences(text) where (50...260).contains(s.count) {
                let l = s.lowercased()
                if l.contains("et al.,") && s.filter({ $0 == "(" }).count > 1 { continue }   // citation lists
                var score = 1
                for c in cues where l.contains(c) { score += 3 }
                if l.contains(" i ") || l.hasPrefix("i ") || l.contains(" my ") || l.contains(" you") { score += 1 }
                if score > (best?.1 ?? 0) { best = (s, score) }
            }
            if let best {
                if best.1 > 1 { return (best.0, p) }
                if fallback == nil { fallback = (best.0, p) }
            }
        }
        return fallback.map { ($0.0, $0.1) }
    }

    /// Up to `maxChars` of cleaned page text centred on a sentence (or the start of the page).
    static func passage(_ doc: PDFDocument, around sentence: String?, page: Int, maxChars: Int) -> String {
        guard page >= 1, page <= doc.pageCount else { return "" }
        var text = cleanPage(doc.page(at: page - 1)?.string ?? "")
        if text.count < 300, page < doc.pageCount {
            text += " " + cleanPage(doc.page(at: page)?.string ?? "")
        }
        guard text.count > maxChars else { return text }
        guard let sentence, let r = text.range(of: sentence) else { return String(text.prefix(maxChars)) }
        let half = max(0, (maxChars - sentence.count) / 2)
        let lo = text.index(r.lowerBound, offsetBy: -half, limitedBy: text.startIndex) ?? text.startIndex
        let hi = text.index(r.upperBound, offsetBy: half, limitedBy: text.endIndex) ?? text.endIndex
        return String(text[lo..<hi])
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
