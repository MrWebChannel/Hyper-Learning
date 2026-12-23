import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// "Drop a book on the turntable": a crate of covers, the selected one spinning with its graph rising above it.
struct LibraryView: View {
    @Binding var selectedId: String
    var onPlay: (String) -> Void

    @Environment(\.modelContext) private var context
    @Query(sort: \BookRecord.addedAt, order: .reverse) private var books: [BookRecord]
    @Query private var allCards: [CardRecord]
    @Query private var allArrows: [ArrowRecord]
    @State private var importing = false
    @State private var errorText: String?
    @State private var showSelfTest = false
    @State private var showBuyerTest = false
    @State private var player = LibraryPlayer()

    private var selected: BookRecord? { books.first { $0.id == selectedId } ?? books.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                SixSPath(title: "Library", current: 0)
                Text(AppVersion.label)
                    .font(.system(size: 15, weight: .bold).monospacedDigit())
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Capsule().fill(Color.white))
                    .padding(.leading, 20)
                Button { showSelfTest = true } label: {
                    Label("AI self-test", systemImage: "stethoscope")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(Theme.violet))
                }
                .padding(.leading, 8)
                Button {
                    player.stop()
                    showBuyerTest = true
                } label: {
                    Label("Buyer test", systemImage: "phone.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(Theme.coral))
                }
                .padding(.leading, 8)
                .sheet(isPresented: $showBuyerTest) { BuyerTestView() }
            }
            .sheet(isPresented: $showSelfTest) { SelfTestView() }
            .padding(.horizontal, 32)
            .padding(.top, 16)

            Text("Drop a book on the turntable")
                .font(Theme.serif(40))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 32)
                .padding(.top, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 18) {
                    ForEach(books) { book in
                        BookCover(book: book, selected: book.id == selected?.id)
                            .onTapGesture { withAnimation(.spring(duration: 0.4)) { selectedId = book.id } }
                            .contextMenu {
                                Button(role: .destructive) {
                                    if selectedId == book.id { selectedId = "" }
                                    PDFStore.delete(book, context: context)
                                } label: {
                                    Label("Remove from Library", systemImage: "trash")
                                }
                            }
                    }
                    addTile
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 18)
            }

            turntable
                .padding(.horizontal, 32)

            HStack(spacing: 12) {
                Button {
                    if let b = selected {
                        if player.isPlaying { player.stop() } else { player.play(thoughts(of: b)) }
                    } else {
                        addSample()
                    }
                } label: {
                    Label(selected == nil ? "Add the sample book" : (player.isPlaying ? "Stop" : "Play the graph"),
                          systemImage: selected == nil ? "book" : (player.isPlaying ? "stop.fill" : "play.fill"))
                }
                .buttonStyle(BigButtonStyle(color: Theme.teal))
                if let b = selected {
                    Button {
                        player.stop()
                        onPlay(b.id)
                    } label: {
                        Label("Open in the Workshop", systemImage: "point.3.connected.trianglepath.dotted")
                    }
                    .buttonStyle(BigButtonStyle(color: Theme.ink))
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 20)
        }
        .background(Theme.paper)
        .onAppear { EventLog.prime(context) }
        .onDisappear { player.stop() }
        .onChange(of: selectedId) { _, _ in player.stop() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { result in
            switch result {
            case .success(let url):
                do {
                    let book = try PDFStore.importPDF(from: url, context: context)
                    selectedId = book.id
                } catch {
                    errorText = error.localizedDescription
                }
            case .failure(let error):
                errorText = error.localizedDescription
            }
        }
        .alert("Couldn't add that PDF",
               isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private var addTile: some View {
        Menu {
            Button { importing = true } label: { Label("Import a PDF…", systemImage: "doc.badge.plus") }
            Button { addSample() } label: { Label("Add the sample (5-E paper)", systemImage: "book") }
        } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Color(hex: 0xCFC7B8), style: StrokeStyle(lineWidth: 2.5, dash: [7, 6]))
                    .frame(width: 160, height: 160)
                    .overlay(Image(systemName: "plus").font(.system(size: 34)).foregroundStyle(Color(hex: 0x9A9387)))
                Text("Add a PDF").font(.system(size: 14)).foregroundStyle(Theme.muted)
            }
        }
    }

    private var turntable: some View {
        let book = selected
        let cards = allCards.filter { $0.bookId == book?.id }
        let arrows = allArrows.filter { $0.bookId == book?.id }
        return VStack(spacing: 10) {
            // Kole (v0.1.36): fixed heights pushed the buttons under the banner on a short window,
            // so the graph and the record shrink to fit (down to a minimum) instead.
            GraphPreview(cards: cards, arrows: arrows, activeId: player.activeId)
                .frame(minHeight: 80, idealHeight: 220, maxHeight: 220)
                .layoutPriority(-1)
            Turntable(label: book?.title ?? "No book yet")
                .frame(minHeight: 70, idealHeight: 170, maxHeight: 170)
                .layoutPriority(-1)
            if player.isPlaying {
                HStack(alignment: .top, spacing: 10) {
                    NovaFace(size: 30, speaking: true)
                    Text(player.line)
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .transition(.opacity)
            } else {
                Text(book.map { "\($0.title) · \($0.pageCount) pages · \(cards.count) thought\(cards.count == 1 ? "" : "s")" } ?? "Add a PDF to start")
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 28).fill(Color.white))
    }

    /// The book's thoughts, oldest first: the order "Play the graph" speaks them in.
    private func thoughts(of book: BookRecord) -> [(id: String, text: String)] {
        allCards.filter { $0.bookId == book.id }
            .sorted { $0.createdAt < $1.createdAt }
            .map { (id: $0.id, text: $0.text) }
    }

    private func addSample() {
        do {
            let book = try PDFStore.addSample(context: context)
            selectedId = book.id
        } catch {
            errorText = error.localizedDescription
        }
    }
}

/// A book shown as a cover in the crate.
struct BookCover: View {
    let book: BookRecord
    let selected: Bool

    static let palette: [Color] = [Color(hex: 0x5B4BC4), Color(hex: 0xC2410C), Theme.teal, Color(hex: 0x9D174D), Color(hex: 0x1D4ED8)]

    private var color: Color {
        let n = book.id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 997 }
        return Self.palette[n % Self.palette.count]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(book.title)
                .font(Theme.serif(19))
                .foregroundStyle(.white)
                .lineLimit(4)
                .padding(14)
                .frame(width: 160, height: 160, alignment: .bottomLeading)
                .background(RoundedRectangle(cornerRadius: 18).fill(color))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.ink, lineWidth: selected ? 4 : 0))
                .shadow(color: .black.opacity(selected ? 0.25 : 0.08), radius: selected ? 10 : 4, y: 4)
                .scaleEffect(selected ? 1.04 : 1)
            Text("PDF · \(book.pageCount) p").font(.system(size: 14)).foregroundStyle(Theme.muted)
        }
    }
}

/// The record on the turntable, with the book's name on the label and a tone arm.
struct Turntable: View {
    let label: String

    var body: some View {
        GeometryReader { geo in
            let w = min(geo.size.width, 560), h = geo.size.height
            ZStack {
                Ellipse().fill(Theme.ink).frame(width: w, height: h * 0.62).offset(y: h * 0.06)
                Ellipse().fill(Color(hex: 0x2A3344)).frame(width: w * 0.86, height: h * 0.5)
                Ellipse().stroke(Color(hex: 0x3A4558), lineWidth: 1).frame(width: w * 0.64, height: h * 0.36)
                Text(label.uppercased())
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .frame(maxWidth: w * 0.42)
                    .background(Capsule().fill(Theme.teal))
                Capsule().fill(Color(hex: 0x9A9387)).frame(width: 7, height: h * 0.42)
                    .rotationEffect(.degrees(35))
                    .offset(x: w * 0.42, y: -h * 0.02)
            }
            .frame(width: geo.size.width, height: h)
        }
    }
}

/// The book's graph rising from the turntable: the learner's own thoughts and connections, scaled to fit.
/// The thought Zu-zu is speaking lights up in coral.
struct GraphPreview: View {
    let cards: [CardRecord]
    let arrows: [ArrowRecord]
    var activeId: String? = nil

    var body: some View {
        Canvas { gc, size in
            guard !cards.isEmpty else {
                // An empty constellation as a hint.
                let pts = [CGPoint(x: 0.5, y: 0.2), CGPoint(x: 0.35, y: 0.45), CGPoint(x: 0.62, y: 0.4), CGPoint(x: 0.45, y: 0.75)]
                for p in pts {
                    let c = CGPoint(x: p.x * size.width, y: p.y * size.height)
                    gc.stroke(Path(ellipseIn: CGRect(x: c.x - 9, y: c.y - 9, width: 18, height: 18)),
                              with: .color(Theme.rule), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                }
                return
            }
            let xs: [CGFloat] = cards.map { CGFloat($0.x) }
            let ys: [CGFloat] = cards.map { CGFloat($0.y) }
            let minX: CGFloat = xs.min() ?? 0, maxX: CGFloat = xs.max() ?? 1
            let minY: CGFloat = ys.min() ?? 0, maxY: CGFloat = ys.max() ?? 1
            let sx: CGFloat = (size.width - 60) / max(1, maxX - minX)
            let sy: CGFloat = (size.height - 40) / max(1, maxY - minY)
            let s: CGFloat = min(sx, sy, 1)
            let ox: CGFloat = (size.width - (maxX - minX) * s) / 2
            let oy: CGFloat = (size.height - (maxY - minY) * s) / 2
            func pt(_ c: CardRecord) -> CGPoint { CGPoint(x: ox + (CGFloat(c.x) - minX) * s, y: oy + (CGFloat(c.y) - minY) * s) }
            for a in arrows {
                guard let f = cards.first(where: { $0.id == a.fromCardId }), let t = cards.first(where: { $0.id == a.toCardId }) else { continue }
                var p = Path(); p.move(to: pt(f)); p.addLine(to: pt(t))
                gc.stroke(p, with: .color(Color(hex: 0x9EC9C5)), lineWidth: 1.5)
            }
            for c in cards {
                let p = pt(c)
                if c.id == activeId {
                    gc.fill(Path(ellipseIn: CGRect(x: p.x - 16, y: p.y - 16, width: 32, height: 32)), with: .color(Theme.coral.opacity(0.25)))
                    gc.fill(Path(ellipseIn: CGRect(x: p.x - 11, y: p.y - 11, width: 22, height: 22)), with: .color(Theme.coral))
                    let label = gc.resolve(Text(c.text).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink))
                    gc.draw(label, at: CGPoint(x: p.x, y: p.y + 24), anchor: .top)
                } else {
                    gc.fill(Path(ellipseIn: CGRect(x: p.x - 9, y: p.y - 9, width: 18, height: 18)), with: .color(Theme.teal))
                }
            }
        }
    }
}
