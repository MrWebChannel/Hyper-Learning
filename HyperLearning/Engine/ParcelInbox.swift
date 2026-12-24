import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

enum ParcelError: LocalizedError {
    case notOurs, newer, tooBig, unreadable, unknownClient, unknownClass, ownClass
    var errorDescription: String? {
        switch self {
        case .notOurs: return "This isn't a file from a coach, a client or a class."
        case .newer: return "This file was made by a newer version of the app. Update yours, then open it again."
        case .tooBig: return "This file is too big to be a coaching or class file."
        case .unreadable: return "This file is damaged. Ask for it to be sent again."
        case .unknownClient: return "This reply isn't from one of the clients in your Office. It may answer a focus sent from another Mac."
        case .unknownClass: return "This work is for a class that isn't on this Mac."
        case .ownClass: return "You made this class on this Mac, so it is already in your Library."
        }
    }
}

/// The only place that knows a parcel travels as a file. A mailbox would send and hand over the same `Parcel`.
enum ParcelFile {
    static let limit = 40_000_000

    static func data(_ p: Parcel) -> Data { Data(TakeJSON.encode(p).utf8) }

    static func read(_ url: URL) throws -> Parcel {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > limit { throw ParcelError.tooBig }
        return try parcel(from: Data(contentsOf: url))
    }

    static func parcel(from data: Data) throws -> Parcel {
        struct Head: Decodable { let format: String; let version: Int }
        guard let head = try? JSONDecoder().decode(Head.self, from: data), head.format == Parcel.format else { throw ParcelError.notOurs }
        guard head.version <= 1 else { throw ParcelError.newer }
        guard let p = try? JSONDecoder().decode(Parcel.self, from: data), abs(p.sentAt.timeIntervalSince1970) < 1e11 else { throw ParcelError.unreadable }
        return p
    }
}

/// Puts an opened parcel where it belongs. What arrives was written elsewhere, so nothing in it is taken on trust.
enum ParcelInbox {
    enum Arrival: Equatable {
        case focus
        case reply(clientId: String)
        case classPlan(courseId: String)
        case classWork(courseId: String)
    }

    static func open(_ p: Parcel, in context: ModelContext) throws -> Arrival {
        let signedOK = TakeSigner.verify(p.manifest, signature: p.signature, publicKey: p.publicKey)
        let known = (try context.fetch(FetchDescriptor<ParcelRecord>())).contains { $0.id == "in." + p.id }
        let arrival: Arrival
        let record: ParcelRecord
        switch p.kind {
        case .focus:
            guard var letter = p.letter(FocusLetter.self) else { throw ParcelError.unreadable }
            if known { return .focus }
            letter = letter.checked
            var state = FocusState()
            if let c = letter.voice { state.media["voice"] = keep(c, from: p.from, in: context) }
            letter.voice = nil
            for i in letter.items.indices {
                if let c = letter.items[i].clip { state.media[letter.items[i].id] = keep(c, from: p.from, in: context) }
                letter.items[i].clip = nil
            }
            record = ParcelRecord(p, body: TakeJSON.encode(letter), incoming: true, signedOK: signedOK)
            record.state = state
            arrival = .focus
        case .reply:
            guard let letter = p.letter(ReplyLetter.self) else { throw ParcelError.unreadable }
            guard let client = try context.fetch(FetchDescriptor<ClientRecord>()).first(where: { $0.id == p.about }) else { throw ParcelError.unknownClient }
            arrival = .reply(clientId: client.id)
            if known { return arrival }
            record = ParcelRecord(p, body: TakeJSON.encode(letter.checked), incoming: true, signedOK: signedOK)
            if client.publicKey.isEmpty { if signedOK { client.publicKey = p.publicKey } } else { record.newKey = client.publicKey != p.publicKey }
        case .classPlan:
            guard let plan = p.letter(ClassPlan.self) else { throw ParcelError.unreadable }
            let courses = try context.fetch(FetchDescriptor<CourseRecord>())
            let old = courses.first { $0.id == p.about }
            if let old, old.teacher.isEmpty { throw ParcelError.ownClass }
            arrival = .classPlan(courseId: p.about)
            if known && old != nil { return arrival }
            let c = old ?? CourseRecord(title: plan.title, kind: .college)
            if old == nil { c.id = p.about; context.insert(c) }
            c.title = plan.title
            c.blurb = plan.blurb
            c.domainsRaw = plan.domains
            c.goalsRaw = plan.goals
            c.colorIndex = plan.colorIndex
            c.teacher = p.from.isEmpty ? "your teacher" : p.from
            c.pdfNames = plan.pdfs.joined(separator: "\n")
            c.sections = merge(plan.sections, keeping: c.sections)
            // The class was deleted here and opened again: its parcel is already on record.
            if known { try context.save(); return arrival }
            record = ParcelRecord(p, body: "", incoming: true, signedOK: signedOK)
        case .classWork:
            guard let letter = p.letter(ClassWork.self) else { throw ParcelError.unreadable }
            guard try context.fetch(FetchDescriptor<CourseRecord>()).contains(where: { $0.id == p.about }) else { throw ParcelError.unknownClass }
            arrival = .classWork(courseId: p.about)
            if known { return arrival }
            record = ParcelRecord(p, body: TakeJSON.encode(letter.checked), incoming: true, signedOK: signedOK)
        }
        context.insert(record)
        try context.save()
        EventLog.append("parcel_opened", detail: "\(p.kind.rawValue) from \(p.from)", bookId: "", in: context)
        return arrival
    }

    /// The teacher's newer list, with the learner's own ticks and choice of PDF kept.
    static func merge(_ new: [CourseSection], keeping old: [CourseSection]) -> [CourseSection] {
        new.map { s in
            var out = s
            out.page = Sane.count(s.page)
            let was = old.first { $0.id == s.id }
            out.done = was?.done ?? false
            out.bookId = was?.bookId ?? ""
            let ticked = Set((was?.activities ?? []).filter(\.done).map(\.id))
            out.activities = s.activities?.map { a in
                var b = a
                b.done = ticked.contains(a.id)
                return b
            }
            return out
        }
    }

    /// Saves a clip that came along into Media and returns its id, or nil if it can't be used.
    private static func keep(_ c: SentClip, from: String, in context: ModelContext) -> String? {
        var place = ""
        if let bytes = c.bytes {
            let ext = c.ext.lowercased()
            guard bytes.count <= SentClip.limit, ["m4a", "mp3", "wav", "aac", "aiff", "aif", "caf", "mp4", "mov", "m4v"].contains(ext) else { return nil }
            place = UUID().uuidString + "." + ext
            guard (try? bytes.write(to: MediaStore.folder.appending(path: place))) != nil else { return nil }
        } else if let url = URL(string: c.link), url.scheme == "https", url.host() != nil {
            place = c.link
        } else {
            return nil
        }
        let m = MediaRecord(title: from.isEmpty ? c.title : "\(c.title), from \(from)", isVideo: c.isVideo, place: place,
                            duration: Sane.seconds(c.duration), courseId: "")
        context.insert(m)
        return m.id
    }

    /// A clip ready to travel. Nil when its file is missing or too big to send.
    static func pack(_ m: MediaRecord) -> SentClip? {
        var c = SentClip(title: m.title, isVideo: m.isVideo, duration: m.duration)
        if m.isLink { c.link = m.place; return c }
        guard let url = m.url, let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= SentClip.limit,
              let bytes = try? Data(contentsOf: url) else { return nil }
        c.bytes = bytes
        c.ext = url.pathExtension
        return c
    }

    /// Notes that a parcel left this Mac. `body` is the letter without its files.
    static func sent(_ p: Parcel, body: String, in context: ModelContext) {
        context.insert(ParcelRecord(p, body: body, incoming: false, signedOK: true))
        try? context.save()
        EventLog.append("parcel_saved", detail: "\(p.kind.rawValue), \(p.about)", bookId: "", in: context)
    }
}

// MARK: - Opening and saving, for any page

struct ParcelDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

/// A parcel waiting to be saved, and what to call it.
struct ParcelToSave {
    let parcel: Parcel
    let body: String
    let name: String
}

/// Asks for a file and opens it. Sits behind the view, so it doesn't clash with the page's own file windows.
struct ParcelOpener: ViewModifier {
    @Binding var isPresented: Bool
    let onOpen: (ParcelInbox.Arrival) -> Void
    @Environment(\.modelContext) private var context
    @State private var problem: String?

    func body(content: Content) -> some View {
        content.background {
            Color.clear
                .fileImporter(isPresented: $isPresented, allowedContentTypes: [.json]) { result in
                    do {
                        onOpen(try ParcelInbox.open(ParcelFile.read(try result.get()), in: context))
                    } catch {
                        problem = error.localizedDescription
                    }
                }
                .alert("Couldn't open that file", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(problem ?? "")
                }
        }
    }
}

/// Asks where to save a parcel, then notes that it was sent.
struct ParcelSaver: ViewModifier {
    @Binding var item: ParcelToSave?
    var onSaved: () -> Void = {}
    @Environment(\.modelContext) private var context
    @State private var problem: String?

    func body(content: Content) -> some View {
        content.background {
            Color.clear
                .fileExporter(isPresented: Binding(get: { item != nil }, set: { if !$0 { item = nil } }),
                              document: item.map { ParcelDocument(data: ParcelFile.data($0.parcel)) },
                              contentType: .json, defaultFilename: item?.name ?? "") { [item] result in
                    switch result {
                    case .success:
                        if let item { ParcelInbox.sent(item.parcel, body: item.body, in: context) }
                        onSaved()
                    case .failure(let error): problem = error.localizedDescription
                    }
                }
                .alert("Couldn't save the file", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(problem ?? "")
                }
        }
    }
}
