import SwiftUI
import SwiftData

/// One mirror, open: a subject, its parts with your thoughts in them, and Zu-zu's one question.
/// Drag a thought in, pick it from a part's + menu, or write a new one. Everything is saved as you go.
struct OpenMirror: View {
    let model: MirrorModel
    let thoughts: [SelfCardRecord]
    /// This mirror's looks, newest first.
    let looks: [MirrorLookRecord]
    let focus: SelfCardRecord?
    let sits: (String) -> [MirrorSeat]
    let onFocus: (String) -> Void
    let onOpen: (String) -> Void
    let onBack: () -> Void
    let onGraph: () -> Void
    @Environment(\.modelContext) private var context
    @Query(sort: \MirrorPlacementRecord.createdAt) private var allPlacements: [MirrorPlacementRecord]
    @State private var lookId: String?
    /// The learner pressed "Look again": show an empty look until something is put in it.
    @State private var fresh = false
    @State private var title = ""
    @State private var writingIn: String?
    @State private var draft = ""
    @State private var answer = ""

    private var look: MirrorLookRecord? { fresh ? nil : (looks.first { $0.id == lookId } ?? looks.first) }
    private var placements: [MirrorPlacementRecord] {
        guard let l = look else { return [] }
        let known = Set(thoughts.map(\.id))
        return allPlacements.filter { $0.lookId == l.id && known.contains($0.selfCardId) }
    }

    private func thought(_ id: String) -> SelfCardRecord? { thoughts.first { $0.id == id } }

    private func placed(in partId: String) -> [MirrorPlacementRecord] {
        let mine = placements.filter { $0.partId == partId }
        // Strongest arrows on top; a stable sort keeps the order they were added otherwise.
        return model.shape == .forces ? mine.sorted { ($0.strength, $1.createdAt) > ($1.strength, $0.createdAt) } : mine
    }

    private var question: MirrorQuestion {
        var filled: [String: [String]] = [:]
        for p in model.parts { filled[p.id] = placed(in: p.id).compactMap { thought($0.selfCardId)?.text } }
        return MirrorQuestion.next(for: model, filled: filled)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    if !model.howTo.isEmpty {
                        Text(model.howTo).font(.system(size: 15)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    }
                    board
                    Text(model.group == .mine ? model.credit : "\(model.credit) The questions are our own wording.")
                        .font(.system(size: 12.5)).foregroundStyle(Theme.muted)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        zuzu
                        if let t = focus { elsewhere(t) }
                        otherThoughts
                    }
                }
                .frame(width: 340)
            }
        }
        .padding(.horizontal, 32).padding(.top, 16).padding(.bottom, 14)
        .onAppear { title = look?.title ?? "" }
        .onChange(of: look?.id) { _, _ in title = look?.title ?? title }
        .onChange(of: title) { _, new in
            if let l = look, l.title != new { l.title = new }
        }
        .onDisappear { try? context.save() }
        .sheet(isPresented: Binding(get: { writingIn != nil }, set: { if !$0 { writingIn = nil } })) { writer }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                SmallCaps("Mirror", color: Theme.violet)
                Text(model.name).font(Theme.serif(30)).foregroundStyle(Theme.ink)
            }
            Spacer()
            Button(action: onBack) { Label("All mirrors", systemImage: "chevron.left") }
                .buttonStyle(ChipStyle(selected: false, dark: false))
            if looks.count > 1 || (fresh && !looks.isEmpty) {
                Menu {
                    ForEach(looks) { l in
                        Button("\(l.title.isEmpty ? "Untitled" : l.title), \(l.createdAt.formatted(date: .abbreviated, time: .shortened))") {
                            fresh = false
                            lookId = l.id
                            title = l.title
                        }
                    }
                } label: {
                    Text("Earlier looks").font(Theme.label(13)).foregroundStyle(Theme.ink)
                        .padding(.horizontal, 14).padding(.vertical, 8).background(Capsule().fill(Theme.segment))
                }
                .fixedSize()
            }
            Button("See my graph", action: onGraph).buttonStyle(ChipStyle(selected: false, dark: false))
        }
    }

    // MARK: The board

    private var board: some View {
        VStack(spacing: 12) {
            VStack(spacing: 2) {
                TextField("Name it", text: $title)
                    .textFieldStyle(.plain).font(Theme.serif(22)).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
                Text(model.subject).font(.system(size: 13)).foregroundStyle(Theme.muted)
            }
            ScrollView {
                switch model.shape {
                case .forces: forces
                case .rings: rings
                case .fishbone: fishbone
                case .scale: scale
                case .boxes, .lotus: boxes
                }
            }
            HStack {
                Text(model.shape == .forces ? "Click an arrow to make it stronger or weaker. Dot = the feeling on it."
                                            : "Drag thoughts between parts, or use +.")
                    .font(.system(size: 13)).foregroundStyle(Theme.muted)
                Spacer()
                if let kept = look?.keptAt {
                    Text("Kept \(kept.formatted(date: .abbreviated, time: .omitted))").font(.system(size: 13)).foregroundStyle(Theme.muted)
                    Button("Look again") { fresh = true; lookId = nil; title = "" }.buttonStyle(VioletButton(filled: true))
                } else {
                    Button("Keep this look") { keep() }.buttonStyle(VioletButton(filled: true))
                        .disabled(placements.isEmpty).opacity(placements.isEmpty ? 0.4 : 1)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white))
    }

    private var boxes: some View {
        VStack(spacing: 10) {
            ForEach(Array(model.partRows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: 10) {
                    ForEach(row) { p in partBox(p) }
                }
                // Boxes in a row share the height of the tallest one.
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Rings read from the middle out, each one wrapped around the one before it.
    private var rings: some View {
        var ring = AnyView(EmptyView())
        for (i, p) in model.parts.enumerated() {
            let inner = ring
            let first = i == 0
            ring = AnyView(
                VStack(spacing: 10) {
                    if !first { inner }
                    partContent(p, centered: true)
                }
                .padding(18)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 44).fill(Theme.violet.opacity(first ? 0.2 : 0.07)))
                .overlay(RoundedRectangle(cornerRadius: 44).stroke(Theme.violet.opacity(first ? 1 : 0.4), lineWidth: 2))
                .contentShape(Rectangle())
                .dropDestination(for: String.self) { ids, _ in drop(ids, in: p.id) }
            )
        }
        return ring
    }

    private var fishbone: some View {
        let causes = Array(model.parts.dropFirst())
        let half = (causes.count + 1) / 2
        return HStack(alignment: .center, spacing: 12) {
            VStack(spacing: 0) {
                HStack(alignment: .bottom, spacing: 10) { ForEach(causes.prefix(half)) { p in rib(p, above: true) } }
                Rectangle().fill(Theme.violet).frame(height: 5)
                HStack(alignment: .top, spacing: 10) { ForEach(causes.dropFirst(half)) { p in rib(p, above: false) } }
            }
            Image(systemName: "arrowtriangle.right.fill").font(.system(size: 26)).foregroundStyle(Theme.violet)
            if let head = model.parts.first { partBox(head).frame(width: 220) }
        }
    }

    private func rib(_ p: MirrorPart, above: Bool) -> some View {
        VStack(spacing: 0) {
            if !above { Rectangle().fill(Theme.violet.opacity(0.5)).frame(width: 4, height: 18) }
            partBox(p)
            if above { Rectangle().fill(Theme.violet.opacity(0.5)).frame(width: 4, height: 18) }
        }
        .frame(maxWidth: .infinity)
    }

    private var scale: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(model.ends.0).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer()
                Text(model.ends.1).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.ink)
            }
            ForEach(model.parts) { p in
                ForEach(placed(in: p.id)) { place in
                    ScaleRow(place: place, text: thought(place.selfCardId)?.text ?? "", low: model.ends.0, high: model.ends.1,
                             remove: { takeOut(place) }, moved: { save("mirror_scale", place) })
                }
                HStack {
                    Text(p.title).font(.system(size: 13)).foregroundStyle(Theme.muted)
                    addMenu(p)
                }
            }
        }
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { ids, _ in drop(ids, in: model.parts.first?.id ?? "") }
    }

    private var forces: some View {
        HStack(alignment: .top, spacing: 0) {
            if let left = model.parts.first { side(left, pointsRight: true) }
            RoundedRectangle(cornerRadius: 2).fill(Theme.ink).frame(width: 4).frame(minHeight: 260)
            if model.parts.count > 1 { side(model.parts[1], pointsRight: false) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func side(_ p: MirrorPart, pointsRight: Bool) -> some View {
        let color = tint(p.tone)
        return VStack(alignment: pointsRight ? .trailing : .leading, spacing: 12) {
            SmallCaps(p.title, color: color)
            ForEach(placed(in: p.id)) { place in
                HStack(spacing: 6) {
                    if pointsRight { chip(place, color: color) }
                    Button { stronger(place) } label: {
                        Image(systemName: pointsRight ? "arrowshape.right.fill" : "arrowshape.left.fill")
                            .font(.system(size: CGFloat(14 + place.strength * 9)))
                            .foregroundStyle(color)
                            .frame(width: 56, height: 46)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Strength \(place.strength) of 3")
                    if !pointsRight { chip(place, color: color) }
                }
            }
            addMenu(p)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: pointsRight ? .topTrailing : .topLeading)
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { ids, _ in drop(ids, in: p.id) }
    }

    // MARK: Parts and chips

    private func tint(_ t: MirrorTone) -> Color {
        switch t {
        case .good: return Theme.teal
        case .bad: return Theme.coral
        case .plain, .accent: return Theme.violet
        }
    }

    private func partBox(_ p: MirrorPart) -> some View {
        partContent(p, centered: false)
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 104, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 12).fill(p.tone == .accent ? Theme.violetPale : Theme.paper))
            .contentShape(Rectangle())
            .dropDestination(for: String.self) { ids, _ in drop(ids, in: p.id) }
    }

    private func partContent(_ p: MirrorPart, centered: Bool) -> some View {
        let color = tint(p.tone)
        return VStack(alignment: centered ? .center : .leading, spacing: 8) {
            Text(p.title).font(.system(size: 14, weight: .bold))
                .foregroundStyle(p.tone == .plain ? Theme.muted : (p.tone == .accent ? Theme.violetDeep : color))
            ForEach(placed(in: p.id)) { chip($0, color: color) }
            addMenu(p)
        }
    }

    private func chip(_ place: MirrorPlacementRecord, color: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(thought(place.selfCardId)?.text ?? "").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .onTapGesture { onFocus(place.selfCardId) }
            Spacer(minLength: 0)
            Menu {
                Menu("Feeling") {
                    ForEach(Plutchik.allCases) { f in Button(f.label) { place.feeling = f; save("mirror_feeling", place) } }
                    Button("None") { place.feeling = nil; save("mirror_feeling", place) }
                }
                if model.parts.count > 1 {
                    Menu("Move to") {
                        ForEach(model.parts.filter { $0.id != place.partId }) { q in
                            Button(q.title) { put(place.selfCardId, in: q.id) }
                        }
                    }
                }
                Button("Take it out of this mirror") { takeOut(place) }
            } label: {
                if let f = place.feeling {
                    Circle().fill(f.wheelColor).frame(width: 13, height: 13)
                } else {
                    Image(systemName: "ellipsis").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.muted).frame(width: 13, height: 13)
                }
            }
            .fixedSize()
            .accessibilityLabel(place.feeling.map { "Feeling: \($0.label). More" } ?? "More")
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .frame(maxWidth: 300, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(color.opacity(0.7), lineWidth: place.selfCardId == focus?.id ? 2.5 : 1.5))
        .draggable(place.selfCardId)
    }

    /// Write a new thought here, or pick one you already have. The thought you're looking at comes first.
    private func addMenu(_ p: MirrorPart) -> some View {
        let here = Set(placements.map(\.selfCardId))
        let free = thoughts.filter { !here.contains($0.id) }
        let ordered = free.filter { $0.id == focus?.id } + free.filter { $0.id != focus?.id }
        return Menu {
            Button { draft = ""; writingIn = p.id } label: { Label("Write a new thought\u{2026}", systemImage: "square.and.pencil") }
            ForEach(ordered.prefix(12)) { t in Button(t.text) { put(t.id, in: p.id) } }
        } label: {
            Label("Add a thought", systemImage: "plus")
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.rule, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
        }
        .fixedSize()
    }

    private var writer: some View {
        let p = model.parts.first { $0.id == writingIn }
        return VStack(alignment: .leading, spacing: 14) {
            SmallCaps(p?.title ?? "", color: Theme.violet)
            Text(p?.question ?? "").font(Theme.serif(22)).foregroundStyle(Theme.ink)
            HStack(alignment: .top, spacing: 8) {
                TextField("Say it in your own words", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(2...6).font(.system(size: 16)).foregroundStyle(Theme.ink)
                    .padding(12).background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
                MicButton(text: $draft)
            }
            HStack {
                Spacer()
                Button("Cancel") { writingIn = nil }.buttonStyle(VioletButton(filled: false))
                Button("Add it") {
                    if let id = writingIn { write(draft, in: id) }
                    writingIn = nil
                }
                .buttonStyle(VioletButton(filled: true))
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(minWidth: 460)
        .background(Theme.paper)
    }

    // MARK: Side panel

    private var zuzu: some View {
        let q = question
        return ZuzuCard {
            Text(q.text).font(Theme.serif(18)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 8) {
                TextField("Say it or type it", text: $answer, axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(1...5).foregroundStyle(.white)
                    .padding(10).background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.1)))
                MicButton(text: $answer)
            }
            Button(q.partId == nil ? "Save to my reflections" : "Put it in the mirror") { reply(q) }
                .buttonStyle(VioletButton(filled: true))
                .disabled(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func elsewhere(_ t: SelfCardRecord) -> some View {
        let seats = sits(t.id).filter { $0.id != model.id }
        return MirrorPanel {
            SmallCaps("The same thought in other mirrors", color: Theme.violet)
            Text("\u{201C}\(t.text)\u{201D}").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
            if seats.isEmpty {
                Text("Not in any other mirror yet.").font(.system(size: 13)).foregroundStyle(Theme.muted)
            }
            ForEach(seats) { s in
                Button { onOpen(s.id) } label: {
                    HStack(spacing: 12) {
                        MirrorIcon(model: s.model).frame(width: 60, height: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.model.name).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                            Text(s.part).font(.system(size: 12.5)).foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private var otherThoughts: some View {
        let here = Set(placements.map(\.selfCardId))
        let free = thoughts.filter { !here.contains($0.id) }
        if !free.isEmpty {
            MirrorPanel {
                SmallCaps("Your other thoughts")
                Text("Drag one into the mirror.").font(.system(size: 13)).foregroundStyle(Theme.muted)
                ForEach(free.prefix(20)) { t in
                    Text(t.text).font(.system(size: 14)).foregroundStyle(Theme.ink)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.violet.opacity(0.5), lineWidth: 1.5))
                        .onTapGesture { onFocus(t.id) }
                        .draggable(t.id)
                }
            }
        }
    }

    // MARK: Actions

    /// The look being filled in, made when the first thought goes in.
    private func currentLook() -> MirrorLookRecord {
        if let l = look { return l }
        let l = MirrorLookRecord(mirrorId: model.id)
        l.title = title
        context.insert(l)
        lookId = l.id
        fresh = false
        EventLog.append("mirror_look_started", detail: model.name, bookId: "", in: context)
        return l
    }

    /// Puts a thought in a part, or moves it there if it is already in this look.
    private func put(_ thoughtId: String, in partId: String) {
        guard let t = thought(thoughtId) else { return }
        let here = placements.first { $0.selfCardId == thoughtId }
        let l = currentLook()
        // Placing a thought in a mirror is the learner accepting it.
        if t.statusRaw == "pending" { t.statusRaw = "kept" }
        if let p = here {
            p.partId = partId
            save("mirror_moved", p)
        } else {
            let p = MirrorPlacementRecord(lookId: l.id, partId: partId, selfCardId: thoughtId)
            context.insert(p)
            save("mirror_placed", p)
        }
    }

    private func drop(_ ids: [String], in partId: String) -> Bool {
        let mine = ids.filter { thought($0) != nil }
        for id in mine { put(id, in: partId) }
        return !mine.isEmpty
    }

    private func write(_ raw: String, in partId: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let t = SelfCardRecord(text: text, bookId: "", sessionId: "mirror")
        t.statusRaw = "kept"
        context.insert(t)
        let p = MirrorPlacementRecord(lookId: currentLook().id, partId: partId, selfCardId: t.id)
        context.insert(p)
        EventLog.append("self_card_added", detail: text, bookId: "", in: context)
        save("mirror_placed", p)
        onFocus(t.id)
    }

    private func reply(_ q: MirrorQuestion) {
        let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let partId = q.partId {
            write(text, in: partId)
        } else {
            // Like an answer in the Office: it waits in the Lotus until the learner places it.
            context.insert(SelfCardRecord(text: text, bookId: "", sessionId: "mirror"))
            EventLog.append("mirror_answered", detail: "\(model.name): \(q.text) -> \(text)", bookId: "", in: context)
        }
        answer = ""
    }

    private func stronger(_ p: MirrorPlacementRecord) {
        p.strength = p.strength % 3 + 1
        save("mirror_strength", p)
    }

    private func takeOut(_ p: MirrorPlacementRecord) {
        EventLog.append("mirror_taken_out", detail: "\(model.name): \(thought(p.selfCardId)?.text ?? "")", bookId: "", in: context)
        context.delete(p)
        try? context.save()
    }

    private func keep() {
        guard let l = look else { return }
        l.keptAt = Date()
        l.title = title
        EventLog.append("mirror_look_kept", detail: "\(model.name): \(title)", bookId: "", in: context)
    }

    private func save(_ event: String, _ p: MirrorPlacementRecord) {
        let part = model.parts.first { $0.id == p.partId }?.title ?? ""
        EventLog.append(event, detail: "\(model.name), \(part): \(thought(p.selfCardId)?.text ?? "")", bookId: "", in: context)
    }
}

/// A thought on a line between two ends.
private struct ScaleRow: View {
    @Bindable var place: MirrorPlacementRecord
    let text: String
    let low: String
    let high: String
    let remove: () -> Void
    let moved: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(text).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
                Spacer()
                Button(action: remove) { Image(systemName: "xmark").foregroundStyle(Theme.muted) }
                    .buttonStyle(.plain).accessibilityLabel("Take it out of this mirror")
            }
            Slider(value: $place.position, in: 0...1) { editing in if !editing { moved() } }
                .tint(Theme.violet)
                .accessibilityLabel("Between \(low) and \(high)")
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.paper))
    }
}
