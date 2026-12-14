import SwiftUI
import SwiftData

/// The Self matrix, first slice: what you said about your own life in Reflect.
/// Each reflection waits here until you keep it or let it go. Values, moral foundations, interests,
/// feelings and bridges to book cards come in a later build.
struct SelfMatrixView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SelfCardRecord.createdAt, order: .reverse) private var selfCards: [SelfCardRecord]
    @Query private var books: [BookRecord]

    private var pending: [SelfCardRecord] { selfCards.filter { $0.statusRaw == "pending" } }
    private var kept: [SelfCardRecord] { selfCards.filter { $0.statusRaw == "kept" } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Self matrix").font(Theme.serif(34)).foregroundStyle(Theme.ink)
                    Text("What you said about your own life when you reflected. Keep what feels true; it becomes a card about you. Values, interests and bridges to your book cards come later.")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: 640, alignment: .leading)
                }

                if selfCards.isEmpty {
                    Text("Nothing yet. Finish a session with Reflect and say where the book shows up in your own life.")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 20)
                }

                if !pending.isEmpty {
                    SmallCaps("Waiting for you", color: Theme.violet)
                    ForEach(pending) { c in
                        row(c) {
                            HStack(spacing: 8) {
                                Button("Keep") { decide(c, "kept") }
                                    .buttonStyle(ChipStyle(selected: true, dark: false))
                                Button("Let it go") { decide(c, "dismissed") }
                                    .buttonStyle(ChipStyle(selected: false, dark: false))
                            }
                        }
                    }
                }

                if !kept.isEmpty {
                    SmallCaps("About you", color: Theme.violet)
                    ForEach(kept) { c in
                        row(c) { EmptyView() }
                    }
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.paper)
    }

    private func row<Actions: View>(_ c: SelfCardRecord, @ViewBuilder actions: () -> Actions) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Circle().fill(Theme.violet).frame(width: 12, height: 12).padding(.top, 6)
            VStack(alignment: .leading, spacing: 4) {
                Text(c.text).font(.system(size: 17)).foregroundStyle(Theme.ink)
                Text("Reflection · \(books.first { $0.id == c.bookId }?.title ?? "a book") · \(c.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            actions()
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        .frame(maxWidth: 760, alignment: .leading)
    }

    private func decide(_ c: SelfCardRecord, _ status: String) {
        c.statusRaw = status
        try? context.save()
        EventLog.append(status == "kept" ? "self_card_added" : "self_card_dismissed", detail: c.text, bookId: c.bookId, in: context)
    }
}
