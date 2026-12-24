import SwiftUI
import UIKit

/// The locked graphic under the pieces, at its own size (860 x 620).
struct BoardFace: View {
    let board: BoardGraphic

    private static let fills: [BoardShape: [Color]] = [
        .ovals: [Color(hex: 0xC9DAF8), Color(hex: 0xB6D7A8), Color(hex: 0xC9DAF8)],
        .rings: [Color(hex: 0xFDEEDD), Color(hex: 0xF4DDE4), Color(hex: 0xE9EDF2), Color.white],
        .boxes: [Color(hex: 0xC9DAF8), Color(hex: 0xB6D7A8), Color(hex: 0xF4DDE4), Color(hex: 0xFDEEDD)],
    ]

    var body: some View {
        ZStack(alignment: .topLeading) {
            if board.shape == .picture {
                if let image = BoardPictures.image(board.picture) {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: .fit)
                        .frame(width: BoardShape.size.width, height: BoardShape.size.height)
                } else {
                    Text("The picture is missing").font(.ui(20)).foregroundStyle(Theme.muted)
                        .frame(width: BoardShape.size.width, height: BoardShape.size.height)
                }
            } else {
                ForEach(Array(board.shape.areas.enumerated()), id: \.offset) { i, r in area(i, r) }
                // Names go on last, so no area covers one.
                ForEach(Array(board.shape.areas.enumerated()), id: \.offset) { i, r in
                    if board.areas.indices.contains(i), !board.areas[i].isEmpty {
                        Text(board.areas[i]).font(.ui(18, weight: .bold)).foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
                            .frame(width: min(r.width * 0.8, 300))
                            .position(labelSpot(i, r))
                    }
                }
            }
        }
        .frame(width: BoardShape.size.width, height: BoardShape.size.height)
    }

    @ViewBuilder private func area(_ i: Int, _ r: CGRect) -> some View {
        let fill = (Self.fills[board.shape] ?? [])[i % 4]
        if board.shape == .boxes {
            RoundedRectangle(cornerRadius: 20).fill(fill).frame(width: r.width, height: r.height).position(CGPoint(x: r.midX, y: r.midY))
        } else {
            Ellipse().fill(fill).overlay(Ellipse().stroke(Color(hex: 0x54606E), lineWidth: 1.5))
                .frame(width: r.width, height: r.height).position(CGPoint(x: r.midX, y: r.midY))
        }
    }

    /// Ovals name the lowest area at the bottom, the rest at the top; the innermost area is named in its middle.
    private func labelSpot(_ i: Int, _ r: CGRect) -> CGPoint {
        switch board.shape {
        case .ovals:
            if i == 0 { return CGPoint(x: r.midX, y: r.maxY - 26) }
            return i == 2 ? CGPoint(x: r.midX, y: r.midY) : CGPoint(x: r.midX, y: r.minY + 30)
        case .rings: return i == 3 ? CGPoint(x: r.midX, y: r.midY) : CGPoint(x: r.midX, y: r.minY + 26)
        default: return CGPoint(x: r.midX, y: r.minY + 26)
        }
    }
}

/// Pictures for boards, read from disk once.
enum BoardPictures {
    private static var kept: [String: UIImage] = [:]
    static func image(_ file: String) -> UIImage? {
        guard !file.isEmpty else { return nil }
        if let i = kept[file] { return i }
        guard let i = UIImage(contentsOfFile: MediaStore.folder.appending(path: file).path) else { return nil }
        kept[file] = i
        return i
    }
}

/// One piece, as it looks on the board.
struct PieceFace: View {
    static let size = CGSize(width: 158, height: 54)
    let piece: BoardPiece
    var lit = false
    var numbered = true
    var hint = ""

    private var color: Color {
        switch piece.look {
        case .square: return Theme.teal
        case .round: return Theme.violet
        case .own: return Theme.coralInk
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: piece.look == .round ? 27 : 10)
        VStack(alignment: .leading, spacing: 1) {
            Text(piece.name.isEmpty ? "Name this piece" : piece.name).font(.ui(14, weight: .bold)).foregroundStyle(piece.name.isEmpty ? Theme.muted : color)
                .lineLimit(piece.line.isEmpty && hint.isEmpty ? 2 : 1).minimumScaleFactor(0.7)
            if !piece.line.isEmpty || !hint.isEmpty {
                Text(piece.line.isEmpty ? hint : piece.line).font(.ui(12)).foregroundStyle(piece.line.isEmpty ? Theme.muted : Theme.ink)
                    .lineLimit(2).minimumScaleFactor(0.75)
            }
        }
        .padding(.horizontal, piece.look == .round ? 16 : 12).padding(.vertical, 5)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .leading)
        .background(shape.fill(Color.white))
        .overlay(shape.strokeBorder(color, style: StrokeStyle(lineWidth: piece.look == .own ? 2 : 1.5, dash: piece.look == .own ? [6, 4] : [])))
        .overlay { if lit { shape.stroke(Theme.gold, lineWidth: 5) } }
        .overlay(alignment: .topLeading) {
            if numbered && piece.placed {
                Text("\(piece.order)").font(.ui(13, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 24, height: 24).background(Circle().fill(Theme.coral)).offset(x: -9, y: -11)
            }
        }
        .shadow(color: Theme.ink.opacity(0.18), radius: 3, y: 2)
    }
}

/// A board that can't be moved: a thumbnail, a kept arrangement, or the picture in the video.
struct BoardStill: View {
    let picture: BoardPicture
    let width: CGFloat
    var numbered = false

    var body: some View {
        let k = width / BoardShape.size.width
        ZStack(alignment: .topLeading) {
            BoardFace(board: picture.board)
            ForEach(picture.pieces.filter(\.placed)) { p in
                PieceFace(piece: p, lit: p.id == picture.lit, numbered: numbered).position(p.point)
            }
        }
        .frame(width: BoardShape.size.width, height: BoardShape.size.height)
        .scaleEffect(k, anchor: .topLeading)
        .frame(width: width, height: BoardShape.size.height * k, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(picture.board.title), \(picture.pieces.filter(\.placed).count) pieces placed")
    }
}

/// The board you arrange. Pieces that aren't placed wait in rows under it: drag one up to place it, or back down to take it off.
struct BoardCanvas: View {
    let board: BoardGraphic
    let pieces: [BoardPiece]
    var selected: String?
    var lit: String?
    var hint = ""
    let onSelect: (String?) -> Void
    /// The new pieces, and the id of the one that moved.
    let onChange: ([BoardPiece], String) -> Void
    @State private var drag: (id: String, by: CGSize)?

    private static let perRow = 5
    private static let rowHeight: CGFloat = 70

    /// The rows are sized for every piece, so the board doesn't grow while you work.
    private var trayHeight: CGFloat { CGFloat((max(1, pieces.count) + Self.perRow - 1) / Self.perRow) * Self.rowHeight + 22 }

    private func home(_ p: BoardPiece) -> CGPoint {
        if p.placed { return p.point }
        let i = pieces.filter { !$0.placed }.firstIndex { $0.id == p.id } ?? 0
        return CGPoint(x: 86 + CGFloat(i % Self.perRow) * 172, y: BoardShape.size.height + 22 + Self.rowHeight / 2 + CGFloat(i / Self.perRow) * Self.rowHeight)
    }

    var body: some View {
        GeometryReader { geo in
            let full = CGSize(width: BoardShape.size.width, height: BoardShape.size.height + trayHeight)
            let k = max(0.1, min(geo.size.width / full.width, geo.size.height / full.height))
            ZStack(alignment: .topLeading) {
                BoardFace(board: board).contentShape(Rectangle()).onTapGesture { onSelect(nil) }
                RoundedRectangle(cornerRadius: 14).fill(Theme.paper)
                    .frame(width: full.width, height: trayHeight - 12)
                    .position(CGPoint(x: full.width / 2, y: BoardShape.size.height + 12 + (trayHeight - 12) / 2))
                if pieces.allSatisfy(\.placed) {
                    Text(pieces.isEmpty ? "Add a piece to begin." : "Every piece is on the board. Drag one here to take it off.")
                        .font(.ui(15)).foregroundStyle(Theme.muted)
                        .position(CGPoint(x: full.width / 2, y: BoardShape.size.height + 12 + (trayHeight - 12) / 2))
                }
                ForEach(pieces) { p in piece(p, in: full) }
            }
            .frame(width: full.width, height: full.height)
            .coordinateSpace(name: "board")
            .scaleEffect(k, anchor: .topLeading)
            .frame(width: full.width * k, height: full.height * k, alignment: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func piece(_ p: BoardPiece, in full: CGSize) -> some View {
        let by = drag?.id == p.id ? (drag?.by ?? .zero) : .zero
        let at = home(p)
        return PieceFace(piece: p, lit: p.id == selected || p.id == lit, hint: hint)
            .contentShape(Rectangle())
            .onTapGesture { onSelect(p.id) }
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named("board"))
                    .onChanged { v in drag = (p.id, v.translation) }
                    .onEnded { v in
                        drag = nil
                        drop(p, at: CGPoint(x: at.x + v.translation.width, y: at.y + v.translation.height))
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(p.placed ? "\(p.called), number \(p.order), \(board.area(of: p) ?? "on the board")" : "\(p.name.isEmpty ? "Unnamed piece" : p.name), not placed")
            .accessibilityAddTraits(.isButton)
            .position(CGPoint(x: at.x + by.width, y: at.y + by.height))
            .zIndex(drag?.id == p.id ? 2 : (p.id == lit ? 1 : 0))
    }

    private func drop(_ p: BoardPiece, at q: CGPoint) {
        onSelect(p.id)
        if q.y > BoardShape.size.height + 10 {
            if p.placed { onChange(BoardRules.takeOff(p.id, in: pieces), p.id) }
            return
        }
        let hw = PieceFace.size.width / 2, hh = PieceFace.size.height / 2
        let inside = CGPoint(x: min(max(hw, q.x), BoardShape.size.width - hw), y: min(max(hh, q.y), BoardShape.size.height - hh))
        onChange(BoardRules.place(p.id, at: inside, in: pieces), p.id)
    }
}
