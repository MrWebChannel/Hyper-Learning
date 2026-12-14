import Foundation

/// The Mirror's Lotus Blossom board.
/// The center 3x3 is Urde & Greyser's Corporate Brand Identity Matrix (Urde 2013; Urde & Greyser 2016, the CBIRM),
/// turned from "we" to "I". Each of its 8 outer squares opens into a blossom whose 8 petals hold the learner's
/// reflection cards. Each square also has its reputation partner from the CBIRM: how others would judge it.
///
/// Kole is still playing with the names, so every word shown on the board lives in `info` below.
/// Change the wording here and nowhere else.
enum Petal: String, CaseIterable, Identifiable, Codable {
    case offer, people, stand, voice, core, character, drives, act, strengths

    var id: String { rawValue }

    /// The 8 squares around the core, in reading order.
    static let ring: [Petal] = [.offer, .people, .stand, .voice, .character, .drives, .act, .strengths]

    /// Urde's layout: external row on top, internal row at the bottom, core in the middle.
    static let grid: [[Petal]] = [[.offer, .people, .stand],
                                  [.voice, .core, .character],
                                  [.drives, .act, .strengths]]

    var info: PetalInfo {
        switch self {
        case .offer:
            return PetalInfo(short: "What I offer", urde: "Value proposition",
                             question: "What do I give that others find useful?",
                             others: "Relevance", othersQuestion: "How meaningful is what I offer?",
                             hints: ["offer", "give", "help", "useful", "provide", "teach", "serve", "contribute"])
        case .people:
            return PetalInfo(short: "My people", urde: "Relationships",
                             question: "What kind of relationships do I want to build?",
                             others: "Trustworthiness", othersQuestion: "How dependable are my words and deeds?",
                             hints: ["team", "friend", "family", "people", "colleague", "boss", "relationship", "they", "them", "partner"])
        case .stand:
            return PetalInfo(short: "Where I stand", urde: "Position",
                             question: "Where do I want to stand, in my field and in people's minds?",
                             others: "Differentiation", othersQuestion: "How distinct is where I stand?",
                             hints: ["known", "reputation", "different", "unique", "stand", "position", "career", "field", "compete"])
        case .voice:
            return PetalInfo(short: "My voice", urde: "Expression",
                             question: "How do I say and show things so people know it's me?",
                             others: "Recognisability", othersQuestion: "How clear and consistent is my voice?",
                             hints: ["say", "speak", "voice", "words", "tone", "write", "express", "tell", "sound"])
        case .core:
            return PetalInfo(short: "My core", urde: "Brand core",
                             question: "What do I promise, and which values sum me up?",
                             others: "", othersQuestion: "",
                             hints: [])
        case .character:
            return PetalInfo(short: "My character", urde: "Personality",
                             question: "Which qualities make up my character?",
                             others: "Credibility", othersQuestion: "How believable am I?",
                             hints: ["calm", "patient", "anxious", "shy", "honest", "nervous", "scared", "afraid", "personality", "temper", "inside"])
        case .drives:
            return PetalInfo(short: "What drives me", urde: "Mission & vision",
                             question: "What engages me beyond a paycheck, and where am I heading?",
                             others: "Willingness-to-support", othersQuestion: "How much do people want to back what I do?",
                             hints: ["want", "goal", "dream", "purpose", "future", "mission", "meaning", "hope", "why", "matter"])
        case .act:
            return PetalInfo(short: "How I act", urde: "Culture",
                             question: "What are my attitudes? How do I work and behave?",
                             others: "Responsibility", othersQuestion: "How accountable am I?",
                             hints: ["avoid", "wait", "react", "behave", "habit", "always", "usually", "put off", "when", "work"])
        case .strengths:
            return PetalInfo(short: "My strengths", urde: "Competences",
                             question: "What am I particularly good at?",
                             others: "Performance", othersQuestion: "How solid and consistent is my work?",
                             hints: ["good at", "skill", "strength", "able", "talent", "expert", "can", "best at", "know how"])
        }
    }

    /// The name shown on the board: Kole's short name, or Urde & Greyser's own term.
    func name(urde: Bool) -> String { urde ? info.urde : info.short }
}

struct PetalInfo {
    let short: String
    let urde: String
    let question: String
    /// The CBIRM reputation element paired with this square, and its question in the first person.
    let others: String
    let othersQuestion: String
    /// Words that point to this square when the on-device model is off.
    let hints: [String]
}

/// Zu-zu's guess at where a reflection belongs. It is only ever a suggestion: nothing lands until the learner keeps it.
struct PetalGuess {
    let first: Petal
    let second: Petal?
    let reason: String
}
