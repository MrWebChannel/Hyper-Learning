import Foundation

/// The three frameworks the Office checks for consilience (Kole, 2026-12-14):
/// Schwartz's 10 basic values, Haidt's 6 moral foundations (the +1, consilience, is the Office's own row,
/// not a tag), and Holland's RIASEC interests.
enum FoundationFramework: String, CaseIterable, Identifiable {
    case schwartz, haidt, riasec
    var id: String { rawValue }
    var title: String {
        switch self {
        case .schwartz: return "Values (Schwartz)"
        case .haidt: return "Moral foundations (Haidt)"
        case .riasec: return "Interests (RIASEC)"
        }
    }
    var foundations: [ValueFoundation] { ValueFoundation.allCases.filter { $0.framework == self } }
}

/// One tag a self card or a graph arrow can carry. All wording lives here.
enum ValueFoundation: String, CaseIterable, Identifiable {
    // Schwartz
    case selfDirection, stimulation, hedonism, achievement, power, security, conformity, tradition, benevolence, universalism
    // Haidt
    case care, fairness, loyalty, authority, sanctity, liberty
    // Holland RIASEC
    case realistic, investigative, artistic, social, enterprising, conventional

    var id: String { rawValue }

    var framework: FoundationFramework {
        switch self {
        case .selfDirection, .stimulation, .hedonism, .achievement, .power,
             .security, .conformity, .tradition, .benevolence, .universalism: return .schwartz
        case .care, .fairness, .loyalty, .authority, .sanctity, .liberty: return .haidt
        case .realistic, .investigative, .artistic, .social, .enterprising, .conventional: return .riasec
        }
    }

    var title: String {
        switch self {
        case .selfDirection: return "Self-direction"
        case .stimulation: return "Stimulation"
        case .hedonism: return "Hedonism"
        case .achievement: return "Achievement"
        case .power: return "Power"
        case .security: return "Security"
        case .conformity: return "Conformity"
        case .tradition: return "Tradition"
        case .benevolence: return "Benevolence"
        case .universalism: return "Universalism"
        case .care: return "Care"
        case .fairness: return "Fairness"
        case .loyalty: return "Loyalty"
        case .authority: return "Authority"
        case .sanctity: return "Sanctity"
        case .liberty: return "Liberty"
        case .realistic: return "Realistic"
        case .investigative: return "Investigative"
        case .artistic: return "Artistic"
        case .social: return "Social"
        case .enterprising: return "Enterprising"
        case .conventional: return "Conventional"
        }
    }

    /// A plain gloss, used in the menu and given to the on-device model.
    var gloss: String {
        switch self {
        case .selfDirection: return "thinking and choosing for yourself"
        case .stimulation: return "excitement, novelty and challenge"
        case .hedonism: return "pleasure and enjoying life"
        case .achievement: return "personal success and showing competence"
        case .power: return "status and control over people or resources"
        case .security: return "safety, stability and keeping things calm"
        case .conformity: return "restraint and not upsetting others"
        case .tradition: return "respect for customs and the way things are done"
        case .benevolence: return "caring for the people close to you"
        case .universalism: return "fairness and care for everyone and for nature"
        case .care: return "caring for others and preventing harm"
        case .fairness: return "fair treatment, no cheating"
        case .loyalty: return "standing by your group"
        case .authority: return "respect for roles, rank and order"
        case .sanctity: return "purity, dignity, what is sacred"
        case .liberty: return "freedom from control and bullying"
        case .realistic: return "hands-on work with tools and things"
        case .investigative: return "ideas, analysis and figuring things out"
        case .artistic: return "creating and expressing"
        case .social: return "helping, teaching and supporting people"
        case .enterprising: return "leading, persuading and deciding"
        case .conventional: return "order, data and procedures"
        }
    }

    /// Words that point to this foundation when the on-device model is off.
    var hints: [String] {
        switch self {
        case .selfDirection: return ["my own way", "independent", "choose", "freedom to", "decide for myself"]
        case .stimulation: return ["exciting", "new", "challenge", "bored", "adventure"]
        case .hedonism: return ["fun", "enjoy", "pleasure"]
        case .achievement: return ["success", "succeed", "goal", "achieve", "perform", "win", "results"]
        case .power: return ["control", "status", "boss", "in charge", "power"]
        case .security: return ["safe", "stable", "calm", "secure", "avoid", "put off", "risk"]
        case .conformity: return ["quiet", "fit in", "rules", "polite", "upset"]
        case .tradition: return ["tradition", "always done", "custom", "faith"]
        case .benevolence: return ["team", "family", "friend", "help", "better than they came", "care about"]
        case .universalism: return ["everyone", "fair", "justice", "equal", "planet", "nature"]
        case .care: return ["care", "hurt", "harm", "help", "kind", "support"]
        case .fairness: return ["fair", "unfair", "cheat", "deserve", "equal", "voice", "a say"]
        case .loyalty: return ["loyal", "team", "betray", "stand by", "our people"]
        case .authority: return ["manager", "boss", "decides", "authority", "rank", "respect", "hr"]
        case .sanctity: return ["sacred", "dignity", "pure", "disgust"]
        case .liberty: return ["micromanag", "freedom", "controlled", "bully", "autonomy"]
        case .realistic: return ["build", "fix", "tools", "hands"]
        case .investigative: return ["figure out", "analy", "research", "why", "understand"]
        case .artistic: return ["create", "design", "write", "express", "story"]
        case .social: return ["teach", "listen", "help", "people", "coach", "hear"]
        case .enterprising: return ["lead", "persuade", "sell", "decide", "run"]
        case .conventional: return ["notes", "organize", "process", "data", "procedure", "plan"]
        }
    }
}

/// A foundation plus whether the card or arrow upholds it or works against it.
struct FoundationTag: Hashable, Identifiable {
    let foundation: ValueFoundation
    let upholds: Bool
    var id: String { foundation.rawValue }

    /// Stored as "care+" or "fairness-".
    var raw: String { foundation.rawValue + (upholds ? "+" : "-") }

    init(_ foundation: ValueFoundation, upholds: Bool) {
        self.foundation = foundation
        self.upholds = upholds
    }

    init?(raw: String) {
        let t = raw.trimmingCharacters(in: .whitespaces)
        guard let last = t.last, last == "+" || last == "-",
              let f = ValueFoundation(rawValue: String(t.dropLast())) else { return nil }
        self.init(f, upholds: last == "+")
    }

    /// Parses a stored list. "-" alone means "asked, nothing found".
    static func list(_ raw: String) -> [FoundationTag] {
        raw.split(separator: ",").compactMap { FoundationTag(raw: String($0)) }
    }

    static func store(_ tags: [FoundationTag]) -> String {
        tags.map(\.raw).joined(separator: ",")
    }
}
