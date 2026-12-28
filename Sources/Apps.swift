import AppKit
import SwiftUI

/// Places for the programs one starts often: a small dock inside the panel. Five in a row; the second row
/// appears with the sixth program, the third as soon as two rows are full. Programs are removed only in the settings, so no stray click loses one.
struct AppsRow: View {
    @ObservedObject var model: Model
    var add: () -> Void = {}
    @State private var bounced: Int?   // the icon that has just been clicked
    @State private var size: CGFloat = 1
    @State private var lift: CGFloat = 0
    @State private var hovered: Int?   // the icon under the pointer
    static let perRow = 5, places = 15
    static func rows(_ count: Int) -> Int { count >= 2 * perRow ? 3 : count > perRow ? 2 : 1 }

    var body: some View {
        VStack(spacing: 4) {
            ForEach(0..<Self.rows(model.apps.count), id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<Self.perRow, id: \.self) { place(row * Self.perRow + $0).frame(maxWidth: slot) }
                }
                .frame(maxWidth: .infinity)
                .zIndex(bounced.map { $0 / Self.perRow == row } == true ? 1 : 0)
            }
        }
        .padding(.horizontal, -6)   // five large icons use a little of the panel's margins
        .spot("apps")
    }

    /// The icons stand close together in the middle, with the same gap at every size. Each carries a clear
    /// margin of its own, about a tenth of its side all round, which is why the step is less than the side.
    private var slot: CGFloat { CGFloat(model.appSize) * 0.81 + 13 }

    private func place(_ i: Int) -> some View {
        let path = i < model.apps.count ? model.apps[i] : nil
        let side = CGFloat(model.appSize)
        return ZStack {
            Group {
                if let path {
                    Image(nsImage: AppList.icon(path)).resizable()
                        .frame(width: side, height: side)
                } else {
                    ZStack {
                        SquareGauge(radius: 11).stroke(Color.primary.opacity(0.14), lineWidth: 2.5)
                        Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).opacity(0.7)
                    }
                    .frame(width: side - 12, height: side - 12)
                }
            }
            .frame(width: min(60, side), height: side)
            .scaleEffect(bounced == i ? size : 1)
            .offset(y: bounced == i ? lift : 0)
            // A little larger under the pointer, so that it is clear which one a click opens.
            .scaleEffect(hovered == i ? 1.1 : 1)
            .animation(.easeOut(duration: 0.12), value: hovered)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside { hovered = i } else if hovered == i { hovered = nil }
            }
            .onTapGesture {
                bounce(i)
                if let path {
                    NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init())
                } else {
                    // After the bounce, so that it is seen before the window flows out.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { add() }
                }
            }
        }
        .help(path.map { AppList.name($0) } ?? "Add an application")
        .zIndex(bounced == i || hovered == i ? 1 : 0)   // grows over its neighbours
    }

    /// Squeezed, thrown up and larger than before, then wobbling down into place.
    private func bounce(_ i: Int) {
        bounced = i
        withAnimation(.easeOut(duration: 0.1)) { size = 0.65; lift = 3 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            withAnimation(.easeOut(duration: 0.16)) { size = 1.35; lift = -12 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.28)) { size = 1; lift = 0 }
        }
    }
}

enum AppList {
    /// Asking the system for an icon is not free, and the panel redraws often: each is fetched once.
    private static let icons = NSCache<NSString, NSImage>()
    static func icon(_ path: String) -> NSImage {
        if let known = icons.object(forKey: path as NSString) { return known }
        let image = NSWorkspace.shared.icon(forFile: path)
        icons.setObject(image, forKey: path as NSString)
        return image
    }

    static func name(_ path: String) -> String {
        FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
    }

    static func installed() -> [String] {
        let folders = ["/Applications", "/Applications/Utilities", "/System/Applications",
                       "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
        let found = folders.flatMap { folder in
            ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [])
                .filter { $0.hasSuffix(".app") }.map { folder + "/" + $0 }
        }
        return (found + ["/System/Library/CoreServices/Finder.app"])
            .sorted { name($0).localizedCaseInsensitiveCompare(name($1)) == .orderedAscending }
    }
}

/// The window the "+" opens: every installed program, with a search field.
struct AppPicker: View {
    @ObservedObject var model: Model
    var close: () -> Void = {}
    @State private var search = ""
    @State private var all = AppList.installed()
    @FocusState private var searching: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FormHeader(title: "Add application", close: close)
            TextField("Search", text: $search)
                .textFieldStyle(.plain).font(.system(size: 13)).padding(8)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.08)))
                .focused($searching)
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 8) {
                    ForEach(shown, id: \.self) { path in
                        VStack(spacing: 3) {
                            Image(nsImage: AppList.icon(path)).resizable().frame(width: 40, height: 40)
                            Text(AppList.name(path)).font(.system(size: 10)).lineLimit(2)
                                .multilineTextAlignment(.center).frame(height: 26, alignment: .top)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if !model.apps.contains(path) && model.apps.count < AppsRow.places { model.apps.append(path) }
                            close()
                        }
                    }
                }
            }
            // Fixed: the form's background sizes itself to its content, which here would be every program.
            .frame(height: 340)
        }
        .modifier(FormBackground(width: 340))
        .onAppear { searching = true }
    }

    private var shown: [String] {
        let open = all.filter { !model.apps.contains($0) }
        return search.isEmpty ? open : open.filter { AppList.name($0).localizedCaseInsensitiveContains(search) }
    }
}
