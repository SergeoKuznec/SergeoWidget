import AppKit
import SwiftUI

/// A temporary place for files: drop them in, open the destination, drag them all out at once.
/// Only the paths are kept; the files stay where they are until they are dropped somewhere.
struct ShelfView: View {
    @ObservedObject var model: Model
    let width: CGFloat

    private var accent: Color { Color(nsColor: model.batteryColor.nsColor) }
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(model.shelf.isEmpty ? "FILES" : "FILES · \(model.shelf.count)")
                    .font(.system(size: 11, weight: .semibold)).opacity(PanelColor.faded(0.55))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(dragHandle)
                choice("Copy", on: !model.shelfMoves) { model.shelfMoves = false }
                choice("Move", on: model.shelfMoves) { model.shelfMoves = true }
                if !model.shelf.isEmpty {
                    Image(systemName: "trash").font(.system(size: 11, weight: .semibold)).opacity(PanelColor.faded(0.6))
                        .frame(width: 20, height: 20).contentShape(Rectangle())
                        .onTapGesture { model.shelf = [] }
                        .help("Empty the shelf (the files are not touched)")
                }
            }
            contents
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(targeted ? 0.16 : 0.07)))
                .overlay(RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(targeted ? accent : Color.primary.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: model.shelf.isEmpty ? [4, 3] : [])))
                .overlay(dragHandle)
            if !model.shelf.isEmpty {
                HStack(spacing: 6) {
                    share("Mail", "envelope", .composeEmail)
                    share("AirDrop", "dot.radiowaves.left.and.right", .sendViaAirDrop)
                }
            }
        }
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            model.addToShelf(urls)
            return true
        } isTargeted: { targeted = $0 }
    }

    @ViewBuilder private var contents: some View {
        if model.shelf.isEmpty {
            Text("Drop files here").font(.system(size: 12)).opacity(PanelColor.faded(0.45))
        } else {
            let fit = max(1, Int((width - 50) / 40))
            HStack(spacing: 6) {
                ForEach(model.shelf.prefix(fit), id: \.self) { url in
                    Image(nsImage: AppList.icon(url.path))
                        .resizable().frame(width: 34, height: 34).help(url.lastPathComponent)
                }
                if model.shelf.count > fit {
                    Text("+\(model.shelf.count - fit)").font(.system(size: 12, weight: .semibold)).opacity(0.7)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
        }
    }

    /// Hands the files on the shelf to macOS's own mail or AirDrop window. They stay on the shelf.
    private func share(_ title: String, _ icon: String, _ name: NSSharingService.Name) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
            Text(title)
        }
        .font(.system(size: 11, weight: .medium))
        .frame(maxWidth: .infinity).frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.09)))
        .contentShape(Rectangle())
        .onTapGesture {
            let files = model.shelf.filter { FileManager.default.fileExists(atPath: $0.path) }
            guard !files.isEmpty, let service = NSSharingService(named: name) else { return }
            // The widget is never the active app by itself; without this the window would open behind.
            NSApp.activate(ignoringOtherApps: true)
            service.perform(withItems: files)
        }
    }

    private var dragHandle: some View {
        ShelfDrag(urls: model.shelf, moves: model.shelfMoves, movedAway: { model.shelf = [] },
                  tidy: { model.shelf.removeAll { !FileManager.default.fileExists(atPath: $0.path) } })
    }

    private func choice(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Text(title).font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(on ? Color.black : Color.primary)
            .background(RoundedRectangle(cornerRadius: 6).fill(on ? accent : Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
    }
}

/// The shelf on its own, flowing out of the drop while files are dragged to the screen's edge.
struct ShelfCard: View {
    @ObservedObject var model: Model
    let close: () -> Void
    static let size = CGSize(width: 320, height: 180)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FormHeader(title: "File shelf", close: close)
            ShelfView(model: model, width: Self.size.width - 32)
        }
        .padding(16)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
    }
}

struct ShelfDrag: NSViewRepresentable {
    let urls: [URL]
    let moves: Bool
    let movedAway: () -> Void
    let tidy: () -> Void

    func makeNSView(context: Context) -> ShelfDragView { ShelfDragView() }

    func updateNSView(_ view: ShelfDragView, context: Context) {
        view.urls = urls
        view.moves = moves
        view.movedAway = movedAway
        view.tidy = tidy
    }
}

/// SwiftUI can drag out one item only; this drags the whole shelf.
final class ShelfDragView: NSView, NSDraggingSource {
    var urls: [URL] = []
    var moves = false
    var movedAway: () -> Void = {}
    var tidy: () -> Void = {}
    private var down: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { down = event.locationInWindow }

    override func mouseDragged(with event: NSEvent) {
        guard let down, hypot(event.locationInWindow.x - down.x, event.locationInWindow.y - down.y) > 3 else { return }
        self.down = nil
        let here = convert(event.locationInWindow, from: nil)
        let items = urls.filter { FileManager.default.fileExists(atPath: $0.path) }.enumerated().map { i, url in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let shift = CGFloat(min(i, 6)) * 4
            item.setDraggingFrame(NSRect(x: here.x - 16 + shift, y: here.y - 16 - shift, width: 32, height: 32),
                                  contents: NSWorkspace.shared.icon(forFile: url.path))
            return item
        }
        if !items.isEmpty { beginDraggingSession(with: items, event: event, source: self) }
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        // Most programs (browsers, messengers, mail) only ever copy, and turn down a drag that offers no copy.
        // Finder still moves on the same disk; to another disk it copies, unless Command is held.
        moves ? [.move, .copy, .generic] : .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        // Dropped back on the panel itself: nothing has moved.
        guard moves, window?.frame.contains(screenPoint) != true else { return }
        if operation.contains(.move) || operation.contains(.delete) {
            movedAway()
        } else if operation.contains(.generic) {
            // "Generic" does not say what was done: take off only the files that are no longer there.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [tidy] in tidy() }
        }
    }
}
