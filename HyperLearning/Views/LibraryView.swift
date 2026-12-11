import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \BookRecord.addedAt, order: .reverse) private var books: [BookRecord]
    @State private var importing = false
    @State private var errorText: String?
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("“We perceive, encode, store, retrieve, but to learn is to link.”")
                        .font(.title3.italic())
                        .foregroundStyle(.secondary)
                    Text(AppVersion.label)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.tertiary)

                    if books.isEmpty {
                        emptyState
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 28)], spacing: 28) {
                            ForEach(books) { book in
                                NavigationLink(value: book.id) {
                                    BookCover(book: book)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        PDFStore.delete(book, context: context)
                                    } label: {
                                        Label("Remove from Library", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(32)
            }
            .navigationTitle("Library")
            .onAppear { EventLog.prime(context) }
            .navigationDestination(for: String.self) { id in
                if let book = books.first(where: { $0.id == id }) {
                    WorkspaceView(book: book)
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button { importing = true } label: { Label("Import a PDF…", systemImage: "doc.badge.plus") }
                        Button { addSample() } label: { Label("Add the sample (5-E paper)", systemImage: "book") }
                    } label: {
                        Label("Add", systemImage: "plus")
                    }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { result in
                switch result {
                case .success(let url):
                    do {
                        let book = try PDFStore.importPDF(from: url, context: context)
                        path.append(book.id)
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
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Your library is empty.")
                .font(.title2.bold())
            Text("Add a PDF to start. Each book gets its own graph of cards and arrows that you build, and Nova learns only from that graph.")
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button { addSample() } label: {
                    Label("Add the sample (5-E paper)", systemImage: "book")
                }
                .buttonStyle(.borderedProminent)
                Button { importing = true } label: {
                    Label("Import a PDF…", systemImage: "doc.badge.plus")
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: 560, alignment: .leading)
    }

    private func addSample() {
        do {
            let book = try PDFStore.addSample(context: context)
            path.append(book.id)
        } catch {
            errorText = error.localizedDescription
        }
    }
}

/// A book shown as a record sleeve.
struct BookCover: View {
    let book: BookRecord

    private var hue: Double {
        Double(book.id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 }) / 360.0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 18)
                    .fill(LinearGradient(colors: [Color(hue: hue, saturation: 0.55, brightness: 0.75),
                                                  Color(hue: hue, saturation: 0.75, brightness: 0.4)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle()
                    .stroke(.white.opacity(0.25), lineWidth: 1)
                    .padding(28)
                Circle()
                    .fill(.black.opacity(0.35))
                    .frame(width: 34, height: 34)
                Text(book.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .aspectRatio(1, contentMode: .fit)
            .shadow(radius: 6, y: 4)
            Text("\(book.pageCount) pages")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
