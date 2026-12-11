import SwiftUI
import PDFKit

/// Lets the workspace read the text the learner selected in the PDF.
final class PDFController {
    weak var view: PDFView?
    var selectionText: String? {
        let s = view?.currentSelection?.string?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (s?.isEmpty ?? true) ? nil : s
    }
}

struct PDFKitView: UIViewRepresentable {
    let document: PDFDocument
    let controller: PDFController
    @Binding var currentPage: Int   // 1-based

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.displayDirection = .vertical
        v.document = document
        controller.view = v
        NotificationCenter.default.addObserver(context.coordinator,
                                               selector: #selector(Coordinator.pageChanged(_:)),
                                               name: .PDFViewPageChanged, object: v)
        if let p = document.page(at: max(0, currentPage - 1)) { v.go(to: p) }
        context.coordinator.lastSynced = currentPage
        return v
    }

    func updateUIView(_ v: PDFView, context: Context) {
        context.coordinator.parent = self
        if v.document !== document { v.document = document }
        // Only move when the page was changed from outside (a page check, a "Show" button).
        if currentPage != context.coordinator.lastSynced {
            context.coordinator.lastSynced = currentPage
            if let p = document.page(at: max(0, min(document.pageCount - 1, currentPage - 1))) { v.go(to: p) }
        }
    }

    final class Coordinator: NSObject {
        var parent: PDFKitView
        var lastSynced = 1

        init(_ parent: PDFKitView) { self.parent = parent }

        @objc func pageChanged(_ n: Notification) {
            guard let v = n.object as? PDFView, let doc = v.document, let cur = v.currentPage else { return }
            let idx = doc.index(for: cur) + 1
            guard idx != lastSynced else { return }
            lastSynced = idx
            DispatchQueue.main.async { self.parent.currentPage = idx }
        }
    }
}
