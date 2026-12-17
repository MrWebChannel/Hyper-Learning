import Foundation
import SwiftData

/// One item of a questionnaire: Kole's words, and the key it scores toward (a value, an interest, a lotus square…).
struct QItem {
    let text: String
    let key: String
    init(_ text: String, key: String) {
        self.text = text
        self.key = key
    }
}

/// Kole's questionnaire workbook, as the app uses it (Kole, 2026-12-17).
/// Free core: RAISEC, Values-FM, Self-Clarity, Brand Matrix, ODORS, and MoralFoundation once Kole has reworded it
/// (adding Liberty items for 6+1). Everything else unlocks only with an HCS book or course edition, and none of its
/// wording is in this repo. Starter sheets are taken at signup and retaken in each course.
struct Questionnaire: Identifiable {
    let id: String
    let title: String
    let purpose: String
    let instructions: String
    /// The answer labels, lowest first. The stored answer is 1...scale.count.
    let scale: [String]
    let items: [QItem]
    /// One of the three starter sheets (RAISEC, Values-FM, MoralFoundation), in Kole's order.
    let isStarter: Bool
    /// Not ready yet: shown, but can't be taken (MoralFoundation, waiting for Kole's rewording).
    let comingNote: String?

    var ready: Bool { comingNote == nil && !items.isEmpty }

    static let raisec = Questionnaire(
        id: "raisec", title: "Interests (RAISEC)",
        purpose: "Your Holland code: the three kinds of work you like most.",
        instructions: "For each activity, select L = Like, I = Indifferent, D = Dislike.",
        scale: ["Dislike", "Indifferent", "Like"], items: raisecItems, isStarter: true, comingNote: nil)

    static let values = Questionnaire(
        id: "values-fm", title: "Values (Values-FM)",
        purpose: "Your ten Schwartz values: what you say matters to you.",
        instructions: "Here we briefly describe some people. Please read each description and think about how much each person is or is not like you.",
        scale: ["Not like me at all", "Not like me", "A little like me", "Somewhat like me", "Like me", "Very much like me"],
        items: valuesItems, isStarter: true, comingNote: nil)

    static let moral = Questionnaire(
        id: "moral-foundation", title: "Moral foundations (Haidt 6+1)",
        purpose: "Care, fairness, loyalty, authority, sanctity, liberty, and consilience.",
        instructions: "", scale: [], items: [], isStarter: true,
        comingNote: "Coming: Kole is rewording this sheet and adding Liberty items.")

    static let clarity = Questionnaire(
        id: "self-clarity", title: "Self-Concept Clarity",
        purpose: "How clear and steady your sense of yourself is. Taken before and after a course.",
        instructions: "Scale ranges from 1 (strongly disagree) to 5 (strongly agree).",
        scale: ["Strongly disagree", "Disagree", "Neither", "Agree", "Strongly agree"],
        items: clarityItems, isStarter: false, comingNote: nil)

    static let brand = Questionnaire(
        id: "brand-matrix", title: "Brand Matrix",
        purpose: "How your current work feeds each square of your identity matrix.",
        instructions: "Based on the role and work you are doing now, answer these questions:",
        scale: ["Not very much at all", "Kinda a little", "Somewhat", "Mostly all the time", "Almost always"],
        items: brandItems, isStarter: false, comingNote: nil)

    static let odors = Questionnaire(
        id: "odors", title: "ODORS (beta)",
        purpose: "Organizational Dysfunction Objective Response Scale: how the place you work thinks and acts.",
        instructions: "Answer each item based on the organization you currently work at, or most recently worked at.",
        scale: ["Practically Never", "Mostly Never", "Half of the time", "Most of the time", "Practically Always"],
        items: odorsItems, isStarter: false, comingNote: nil)

    /// Free sheets, starters first in Kole's order.
    static let free: [Questionnaire] = [raisec, values, moral, clarity, brand, odors]

    /// Sheets an HCS course edition unlocks. Names only: their wording is never in the app until unlocked.
    static let lockedNames = ["Buzzsaw", "Decider (Tetra-Borg)", "Commits", "Hero-J", "PDCA", "ABP",
                              "Proto 1–3", "Leadership and work sheets"]

    static func find(_ id: String) -> Questionnaire? { free.first { $0.id == id } }
}

/// One time a learner took a sheet. `courseId` is "" for signup, else the book (course) it was retaken for.
@Model
final class QuestionnaireRunRecord {
    @Attribute(.unique) var id: String
    var sheetId: String
    var courseId: String
    /// Answers in item order, 1-based, comma separated; 0 = skipped.
    var answersRaw: String
    var takenAt: Date

    init(sheetId: String, courseId: String, answers: [Int]) {
        self.id = "qrun." + UUID().uuidString
        self.sheetId = sheetId
        self.courseId = courseId
        self.answersRaw = answers.map(String.init).joined(separator: ",")
        self.takenAt = Date()
    }

    var answers: [Int] { answersRaw.split(separator: ",").map { Int($0) ?? 0 } }
}

/// Scoring, as in Kole's sheets. Plain arithmetic.
enum QScore {
    /// RAISEC: count of Likes per interest; the top three make the Holland code.
    static func raisec(_ answers: [Int]) -> (counts: [ValueFoundation: Int], code: String) {
        var counts: [ValueFoundation: Int] = [:]
        for (i, item) in Questionnaire.raisecItems.enumerated() where i < answers.count && answers[i] == 3 {
            if let f = ValueFoundation(rawValue: item.key) { counts[f, default: 0] += 1 }
        }
        // Most Likes first; ties keep R-I-A-S-E-C order.
        let top = FoundationFramework.riasec.foundations.enumerated().sorted { a, b in
            let ca = counts[a.element] ?? 0, cb = counts[b.element] ?? 0
            return ca != cb ? ca > cb : a.offset < b.offset
        }.prefix(3).map(\.element)
        return (counts, top.map { String($0.title.prefix(1)) }.joined())
    }

    /// Values-FM: the average answer (1–6) per Schwartz value. Kole's sheet adds them up; averages keep values with
    /// three items and values with six on the same footing.
    static func values(_ answers: [Int]) -> [ValueFoundation: Double] {
        var sum: [ValueFoundation: Double] = [:], n: [ValueFoundation: Double] = [:]
        for (i, item) in Questionnaire.valuesItems.enumerated() where i < answers.count && answers[i] > 0 {
            guard let f = ValueFoundation(rawValue: item.key) else { continue }
            sum[f, default: 0] += Double(answers[i])
            n[f, default: 0] += 1
        }
        return sum.reduce(into: [:]) { out, e in out[e.key] = e.value / max(1, n[e.key] ?? 1) }
    }

    /// Schwartz's four higher-order values, from the ten averages.
    static func higherOrder(_ v: [ValueFoundation: Double]) -> [(String, Double)] {
        func avg(_ fs: [ValueFoundation]) -> Double { fs.map { v[$0] ?? 0 }.reduce(0, +) / Double(fs.count) }
        return [("Openness to change", avg([.selfDirection, .stimulation, .hedonism])),
                ("Conservation", avg([.security, .conformity, .tradition])),
                ("Self-enhancement", avg([.power, .achievement])),
                ("Self-transcendence", avg([.universalism, .benevolence]))]
    }

    /// Self-Concept Clarity total, 12–60 (Kole's sheet: average about 38–40).
    static func clarity(_ answers: [Int]) -> Int {
        Questionnaire.clarityItems.enumerated().reduce(0) { total, e in
            guard e.offset < answers.count, answers[e.offset] > 0 else { return total }
            let a = answers[e.offset]
            return total + (e.element.key == "plain" ? a : 6 - a)
        }
    }

    /// Brand Matrix: each square's answer, and the four lines through the core (Kole's sheet: 30 or less is weak).
    static func brand(_ answers: [Int]) -> (squares: [Petal: Int], lines: [(String, Int)]) {
        var sq: [Petal: Int] = [:]
        for (i, item) in Questionnaire.brandItems.enumerated() where i < answers.count {
            if let p = Petal(rawValue: item.key) { sq[p] = answers[i] }
        }
        func s(_ p: Petal) -> Int { sq[p] ?? 0 }
        let core = s(.core)
        return (sq, [("Character", (s(.voice) + s(.character)) * core),
                     ("Strategy", (s(.drives) + s(.stand)) * core),
                     ("Competition", (s(.offer) + s(.strengths)) * core),
                     ("Interaction", (s(.act) + s(.people)) * core)])
    }

    /// ODORS: the four scores (D-Funk, Functional, Maladaptive out of 75; Resilience / Flexibility out of 30).
    static func odors(_ answers: [Int]) -> [(String, Int, Int)] {
        func sum(_ r: Range<Int>) -> Int { r.reduce(0) { $0 + ($1 < answers.count ? answers[$1] : 0) } }
        return [("D-Funk (System 1)", sum(0..<15), 75), ("Functional (System 2)", sum(15..<30), 75),
                ("Maladaptive", sum(30..<45), 75), ("Resilience / Flexibility", sum(45..<51), 30)]
    }

    /// Kole's interpretation notes for ODORS, picked by the same comparisons as his sheet.
    static func odorsNote(_ s: [(String, Int, Int)]) -> String {
        guard s.count == 4 else { return "" }
        let dfunk = s[0].1, functional = s[1].1, mal = s[2].1, res = s[3].1
        // "High" and "low" aren't numbers in Kole's sheet: 60% of the maximum and half of it are a first guess.
        if mal > 45 && res < 15 { return "High Maladaptive + Low Resilience: elevated risk of burnout, disengagement, and turnover. Examine workload, psychological safety, and support systems." }
        if mal > functional { return "Maladaptive > Functional: dysfunction patterns are outpacing healthy structures. Significant leadership or cultural intervention likely needed." }
        if abs(dfunk - functional) <= 5 { return "D-Funk ≈ Functional: the organization is operating with mixed signals. Reactive tendencies are balanced by structured behavior. Likely manageable but inconsistent." }
        if functional > dfunk { return "Functional > D-Funk: the organization operates deliberately and systematically. Strength in structure. May lack agility or responsiveness to change." }
        return "D-Funk > Functional: reactive, fast-twitch decision culture. The organization is running on intuition more than process. Examine leadership practices."
    }
}
