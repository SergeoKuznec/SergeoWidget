import AppKit
import SwiftUI
import ServiceManagement

final class Hosting<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Drags the panel from any point. SwiftUI content swallows mouse events, so
/// isMovableByWindowBackground alone does not move it.
final class DragPanel: NSPanel {
    var onDragStart: () -> Void = {}
    var onDragEnd: () -> Void = {}
    var canDrag = true
    var onMenu: (NSEvent) -> Void = { _ in }
    var onDropCarry: (NSEvent) -> Bool = { _ in false }
    private var grab: NSPoint?   // mouse position inside the window at mouse down
    private var dragging = false

    override func sendEvent(_ event: NSEvent) {
        if onDropCarry(event) { return }
        switch event.type {
        case .rightMouseDown:
            onMenu(event)
            return
        case .leftMouseDown where event.modifierFlags.contains(.control):
            onMenu(event)
            return
        case .leftMouseDown:
            // A drag that starts on the file shelf takes the files, not the panel.
            grab = contentView?.hitTest(event.locationInWindow) is ShelfDragView ? nil : event.locationInWindow
            dragging = false
        case .leftMouseDragged:
            guard let grab, canDrag else { break }
            let p = event.locationInWindow
            if !dragging && hypot(p.x - grab.x, p.y - grab.y) < 4 { break }
            if !dragging { onDragStart() }
            dragging = true
            let mouse = convertPoint(toScreen: p)
            setFrameOrigin(NSPoint(x: mouse.x - grab.x, y: mouse.y - grab.y))
            return
        case .leftMouseUp:
            grab = nil
            if dragging {
                dragging = false
                onDragEnd()
                // Release far outside, so the drag is not also taken as a click.
                if let away = NSEvent.mouseEvent(with: .leftMouseUp, location: NSPoint(x: -9999, y: -9999),
                                                 modifierFlags: [], timestamp: event.timestamp, windowNumber: windowNumber,
                                                 context: nil, eventNumber: event.eventNumber, clickCount: 1, pressure: 0) {
                    super.sendEvent(away)
                }
                return
            }
        default:
            break
        }
        super.sendEvent(event)
    }
}

/// The window of the countdown, the new-event form and reminders. It reaches back to the
/// panel's edge, so the drop can be born there (see Liquid.swift).
/// Borderless windows refuse keyboard input unless told otherwise.
final class EditorPanel: NSPanel {
    static let openTime = 0.9, closeTime = 0.6

    var takesKeyboard = true
    override var canBecomeKey: Bool { takesKeyboard }
    override func cancelOperation(_ sender: Any?) { dismiss() }   // Esc

    private(set) var closing = false
    var onDismiss: () -> Void = {}
    private let drop = DropState()

    /// The window is already at the card's resting place; grow it back to the panel.
    func present(_ content: AnyView, from panel: NSRect, button: NSRect) {
        var f = frame
        let card = f.size
        let side: DropShape.Side
        let gap: CGFloat
        if f.maxY <= panel.minY {          // below the panel
            side = .below
            gap = panel.minY - f.maxY
            f.size.height += gap
        } else if f.minX >= panel.maxX {   // right of it
            side = .right
            gap = f.minX - panel.maxX
            f.origin.x = panel.maxX
            f.size.width += gap
        } else {                           // left of it
            side = .left
            gap = max(0, panel.minX - f.maxX)
            f.size.width += gap
        }
        // Born exactly opposite the button, and it goes back there.
        let mouth = min(max(button.height, 28), 56)
        let span = side == .below ? card.width : card.height
        let along = side == .below ? button.midX - f.minX : f.maxY - button.midY
        // Beside the panel, a drop born at the very top would sit next to the rounded corner and look
        // as if it came out of thin air: start on the straight part of the edge (corner radius 22).
        let highest = side == .below ? mouth / 2 : 22 + (mouth + 40) / 2 + 20
        let anchor = min(max(along, highest), span - mouth / 2)
        let shape = DropShape(side: side, card: card, gap: max(gap, 0), anchor: anchor, mouth: mouth)
        setFrame(f, display: false)
        drop.shape = shape
        let resizing = content.environment(\.cardResized) { [weak self] height in
            DispatchQueue.main.async { self?.resize(cardHeight: height) }
        }
        let host = Hosting(rootView: DropView(state: drop, shape: shape, content: AnyView(resizing)))
        host.sizingOptions = []
        contentView = host
        if takesKeyboard { makeKeyAndOrderFront(nil) } else { orderFrontRegardless() }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            drop.progress = 1
        } else {
            DispatchQueue.main.async {
                withAnimation(.timingCurve(0.35, 0.1, 0.25, 1, duration: Self.openTime)) { self.drop.progress = 1 }
            }
        }
    }

    /// The form grew or shrank: its top stays where it is, unless the bottom would leave the screen.
    private func resize(cardHeight height: CGFloat) {
        guard !closing, var shape = drop.shape, abs(height - shape.card.height) > 0.5 else { return }
        let grown = height - shape.card.height
        var f = frame
        f.size.height += grown
        f.origin.y -= grown
        if let bottom = screen?.visibleFrame.minY, f.minY < bottom {
            let up = bottom - f.minY
            f.origin.y += up
            if shape.side != .below { shape.anchor += up }   // the drop still goes back to its button
        }
        shape.card.height = height
        drop.shape = shape
        setFrame(f, display: true)
    }

    func dismiss() {
        guard !closing else { return }
        closing = true
        onDismiss()
        withAnimation(.timingCurve(0.45, 0, 0.55, 1, duration: Self.closeTime)) { drop.progress = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeTime) { self.close() }
    }
}

/// Shows the widget or the side bar.
struct RootView: View {
    @ObservedObject var model: Model
    let widget: AnyView
    let bar: (CGFloat) -> SidebarView

    var body: some View {
        if model.sidebar {
            GeometryReader { g in
                bar(model.barCompact ? (NSScreen.screens.first?.visibleFrame.height ?? g.size.height) : g.size.height)
                    .frame(width: g.size.width, height: g.size.height, alignment: .leading)
            }
        } else {
            widget.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    var panel: DragPanel!
    var editor: EditorPanel?
    var availableUpdate: Update?
    var installingUpdate = false
    private enum Drawer { case countdown, event, list, settings, apps }
    private var drawer = Drawer.countdown   // what the editor window currently holds
    private var countdownSpot = "countdown"   // the button the countdown form came out of
    var reminder: EditorPanel?
    private var queue: [(event: Event, countdownDone: Bool)] = []
    private var dropAlertNumber = 0
    private var lastCheck = Date()

    func applicationDidFinishLaunching(_ note: Notification) {
        scheduleUpdateChecks()
        var view = PanelView(model: model,
                             editCountdown: { [weak self] in self?.toggleCountdown() },
                             openCalendar: { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app")) },
                             addEvent: { [weak self] in self?.toggleAddEvent() })
        view.showCountdowns = { [weak self] in self?.toggleList() }
        view.openSettings = { [weak self] in self?.toggleSettings() }
        view.addApp = { [weak self] in self?.toggleApps() }
        let widget = view.background(GeometryReader { g in
            Color.clear
                .onAppear { [weak self] in self?.resize(g.size) }
                .onChange(of: g.size) { [weak self] _, s in self?.resize(s) }
        })
        let host = Hosting(rootView: RootView(model: model, widget: AnyView(widget)) { [unowned self] height in
            SidebarView(model: model, height: height,
                        editCountdown: { [weak self] in self?.toggleCountdown() },
                        showCountdowns: { [weak self] in self?.toggleList() },
                        addEvent: { [weak self] in self?.toggleAddEvent() },
                        openCalendar: { [weak self] in self?.openCalendarApp() },
                        closeAlert: { [weak self] in self?.closeDropAlert() },
                        openSettings: { [weak self] in self?.toggleSettings() },
                        addApp: { [weak self] in self?.toggleApps() })
        })
        host.sizingOptions = []

        panel = DragPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 500),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        // Just above desktop icons: always under normal windows, still clickable.
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.onDragEnd = { [weak self] in self?.savePosition() }
        // The drawer does not travel with the panel.
        panel.onDragStart = { [weak self] in
            self?.setLifted(false, duration: 0)
            self?.editor?.close()
            self?.reminder?.close()
        }
        panel.contentView = host

        panel.onMenu = { [weak self, weak host] event in
            guard let self, let host else { return }
            NSMenu.popUpContextMenu(self.buildMenu(), with: event, for: host)
        }
        panel.onDropCarry = { [weak self] event in self?.carryDrop(event) ?? false }

        place()
        panel.orderFrontRegardless()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.place() }
        }
        installEditMenu()
        model.editEvent = { [weak self] in self?.editEvent($0) }
        model.start()
        if model.sidebar { applyMode() }
        let hover = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkHover() }
        }
        RunLoop.main.add(hover, forMode: .common)
        // The timer is too coarse for the drop to follow the pointer smoothly.
        NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            // Also opens the closed drop the moment the pointer touches it, without waiting for the timer.
            MainActor.assumeIsolated {
                guard let self, self.model.sidebar, self.model.barCompact, !self.model.barOpen else { return }
                self.checkHover()
            }
        }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkAlerts() }
        }
        RunLoop.main.add(timer, forMode: .common)
        if CommandLine.arguments.contains("--countdowns") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.showList() }
        }
        if CommandLine.arguments.contains("--settings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.showSettings() }
        }
        if CommandLine.arguments.contains("--new-event") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.newEvent() }
        }
        if CommandLine.arguments.contains("--test-alert") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.testAlert() }
        }
        if CommandLine.arguments.contains("--edit-countdown") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.editCountdown() }
        }
    }

    // The saved point is the top-left corner, so the panel grows downwards.
    func place() {
        if model.sidebar { placeBar(); return }
        let d = UserDefaults.standard
        var top: NSPoint
        if d.object(forKey: "x") != nil {
            top = NSPoint(x: d.double(forKey: "x"), y: d.double(forKey: "y"))
        } else {
            let f = NSScreen.screens[0].visibleFrame
            top = NSPoint(x: f.maxX - 340, y: f.maxY - 20)
        }
        // Saved screen may be unplugged now.
        if !NSScreen.screens.contains(where: { $0.frame.contains(NSPoint(x: top.x + 40, y: top.y - 20)) }) {
            let f = NSScreen.screens[0].visibleFrame
            top = NSPoint(x: f.maxX - 340, y: f.maxY - 20)
        }
        panel.setFrameTopLeftPoint(NSPoint(x: top.x, y: top.y + Model.lift))
    }

    func resize(_ size: CGSize) {
        guard size.height > 0, !model.sidebar else { return }
        var f = panel.frame
        f.origin.y = f.maxY - size.height
        f.size = size
        if let screen = panel.screen?.visibleFrame {
            let savedX = UserDefaults.standard.object(forKey: "x") as? Double ?? f.origin.x
            f.origin.x = max(screen.minX, min(savedX, screen.maxX - size.width))
            // Grown past the bottom of the screen, it moves up, and back to its place when it shrinks.
            let savedTop = (UserDefaults.standard.object(forKey: "y") as? Double).map { $0 + Model.lift } ?? f.maxY
            f.origin.y = max(screen.minY, savedTop - size.height)
        }
        panel.setFrame(f, display: true)
    }

    // MARK: side bar

    private var barScreen: NSRect { (panel.screen ?? NSScreen.screens[0]).visibleFrame }
    private var carried: (mouse: CGFloat, offset: CGFloat)?   // the drop is being dragged
    private var justCarried = false                          // the drop was just let go: no opening until the pointer leaves
    private var awaySince: Date?
    private var idleDrag = NSPasteboard(name: .drag).changeCount
    private var shelfAway: Date?

    /// The small shelf: comes out when files are dragged to the drop, without opening the whole panel.
    /// True while it is out and the usual hover must stay quiet.
    private func checkShelf(_ mouse: NSPoint) -> Bool {
        let pressed = NSEvent.pressedMouseButtons & 1 != 0
        let pasteboard = NSPasteboard(name: .drag)
        if !pressed { idleDrag = pasteboard.changeCount }
        guard model.showShelf, model.barCompact, !model.barOpen, editor?.isVisible != true else {
            model.shelfCard = false
            return false
        }
        let s = barScreen
        if !model.shelfCard {
            // Something new on the drag pasteboard with the button down: files are being carried.
            let carrying = pressed && pasteboard.changeCount != idleDrag && pasteboard.types?.contains(.fileURL) == true
            guard carrying, NSRect(x: s.minX - 2, y: dropY - 160, width: 120, height: 320).contains(mouse) else { return false }
            model.shelfShape = true
            model.shelfCard = true
            shelfAway = nil
        }
        let size = ShelfCard.size
        let inside = NSRect(x: s.minX - 2, y: cardY(size.height) - size.height / 2, width: size.width, height: size.height)
            .insetBy(dx: 0, dy: -20).contains(mouse)
        panel.ignoresMouseEvents = !inside
        if inside || pressed {
            shelfAway = nil
        } else if let since = shelfAway {
            // Left alone it goes away by itself: at once when empty, after a while when it holds files.
            if Date().timeIntervalSince(since) > (model.shelf.isEmpty ? 0.6 : 6) { model.shelfCard = false }
        } else {
            shelfAway = Date()
        }
        return true
    }

    private func placeBar() {
        let s = barScreen
        // The drop's window keeps its full size, so nothing jumps while it flows open;
        // while closed it lets every click through to what is underneath.
        let width = model.barOpen || model.barCompact ? SidebarView.wide : SidebarView.thin(compact: false)
        panel.ignoresMouseEvents = model.barCompact && !model.barOpen
        panel.setFrame(NSRect(x: s.minX, y: s.minY, width: width, height: s.height), display: true)
    }

    /// Switches between the desktop widget and the bar.
    func applyMode() {
        closeDrawers()
        model.barOpen = false
        model.barNear = false
        model.shelfCard = false
        model.shelfShape = false
        model.dropAlert = nil
        model.dropAlertOut = false
        panel.ignoresMouseEvents = false   // the side bar decides again in placeBar
        panel.canDrag = !model.sidebar
        // The bar stays above other windows, the widget stays under them.
        panel.level = model.sidebar ? .floating : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        if model.sidebar {
            placeBar()
        } else {
            // The view reports its real height again once it is back.
            panel.setFrame(NSRect(x: 0, y: 0, width: model.width, height: 500), display: false)
            place()
        }
    }

    /// The drop follows the pointer's height while it is near. Screen coordinates grow upwards, the view's downwards.
    private func leanDrop() {
        guard model.sidebar, model.barCompact, !model.barOpen else { return }
        let offset = dropY - NSEvent.mouseLocation.y
        let lean = model.barNear && !model.barBrow ? min(Morph.maxBend, max(-Morph.maxBend, offset)) : 0
        if abs(model.barBend - lean) >= 1 { model.barBend = lean }
    }

    /// Height of the drop on the screen.
    private var dropY: CGFloat { barScreen.midY - model.dropOffset }
    private func cardY(_ card: CGFloat) -> CGFloat { barScreen.midY - model.cardOffset(card, in: barScreen.height) }

    /// The drop can be carried up and down the edge: press at the very edge, by the drop, and drag. It works
    /// on the closed drop and on the opened panel alike, so that opening does not have to wait for a press.
    private func carryDrop(_ event: NSEvent) -> Bool {
        let mouse = NSEvent.mouseLocation, s = barScreen
        switch event.type {
        case .leftMouseDown where !event.modifierFlags.contains(.control):
            guard model.sidebar, model.barCompact, !model.shelfCard, model.dropAlert == nil, editor?.isVisible != true,
                  mouse.x <= s.minX + (model.barOpen ? 14 : 40), abs(mouse.y - dropY) <= 75 + abs(model.barBend) else { return false }
            carried = (mouse.y, model.dropOffset)
        case .leftMouseDragged:
            guard let carried else { return false }
            if abs(mouse.y - carried.mouse) < 3 && !justCarried { break }
            justCarried = true
            if model.barOpen { model.barOpen = false; model.barNear = false }
            model.barBend = 0
            let room = s.height / 2 - 100
            let offset = min(room, max(-room, carried.offset + carried.mouse - mouse.y))
            model.dropOffset = abs(offset) < 12 ? 0 : offset   // the middle catches it
        case .leftMouseUp:
            guard carried != nil else { return false }
            carried = nil
            UserDefaults.standard.set(Double(model.dropOffset), forKey: "dropOffset")
        default: return false
        }
        return true
    }

    private func checkHover() {
        guard model.sidebar, carried == nil else { return }
        let mouse = NSEvent.mouseLocation
        if model.shelfShape && !model.shelfCard && model.barCompact && !model.barOpen && !panel.ignoresMouseEvents && model.dropAlert == nil {
            panel.ignoresMouseEvents = true
        }
        if model.dropAlert == nil {
            let wasOut = model.shelfCard
            if checkShelf(mouse) { return }
            if wasOut { panel.ignoresMouseEvents = model.barCompact && !model.barOpen }
        }
        if let alert = model.dropAlert {
            // Only the notification itself takes clicks, and the panel stays closed under it.
            let s = barScreen
            let card = NSRect(x: s.minX, y: cardY(alert.size.height) - alert.size.height / 2, width: alert.size.width, height: alert.size.height)
            panel.ignoresMouseEvents = !(model.dropAlertOut && card.contains(mouse))
            return
        }
        var target = panel.frame
        if model.barCompact && !model.barOpen {
            // Coming close makes the drop swell; touching it opens the panel.
            let s = barScreen
            let near = NSRect(x: s.minX - 2, y: dropY - 120, width: 90, height: 240).contains(mouse)
            if model.barNear != near { model.barNear = near }
            leanDrop()
            // The leaning tip can be touched where it is.
            let lean = model.barBend, low = min(-65, -lean - 25), high = max(65, -lean + 25)
            target = NSRect(x: s.minX, y: dropY + low, width: 20, height: high - low)
            // Over the drop the window takes the mouse, so that it can be pressed and carried.
            panel.ignoresMouseEvents = !target.insetBy(dx: -2, dy: 0).contains(mouse)
        }
        let inside = target.insetBy(dx: -2, dy: 0).contains(mouse)
        let busy = editor?.isVisible == true || reminder?.isVisible == true && model.barOpen
        if !inside { justCarried = false }
        if !model.barOpen && (model.pinned || inside && !justCarried) {
            awaySince = nil
            // The window grows at once; the view slides open inside it.
            let s = barScreen
            panel.setFrame(NSRect(x: s.minX, y: s.minY, width: SidebarView.wide, height: s.height), display: true)
            panel.ignoresMouseEvents = false
            model.shelfShape = false
            model.barOpen = true
            model.barNear = true
        } else if model.barOpen && !inside && !busy && !model.pinned && NSEvent.pressedMouseButtons & 1 == 0 {
            // Not while the button is down: files may be on their way out of the shelf.
            // As long as chosen in the settings.
            guard let since = awaySince else { awaySince = Date(); return }
            guard Date().timeIntervalSince(since) >= model.hideDelay else { return }
            awaySince = nil
            model.barOpen = false
            model.barNear = false
            panel.ignoresMouseEvents = model.barCompact
            DispatchQueue.main.asyncAfter(deadline: .now() + SidebarView.closeTime + 0.03) { [weak self] in
                guard let self, self.model.sidebar, !self.model.barOpen else { return }
                self.placeBar()
            }
        } else {
            awaySince = nil
        }
    }

    func savePosition() {
        UserDefaults.standard.set(panel.frame.minX, forKey: "x")
        UserDefaults.standard.set(panel.frame.maxY - Model.lift, forKey: "y")
    }

    func buildMenu() -> NSMenu {
        let menu = NSMenu()
        add(menu, "Settings…", #selector(showSettings as () -> Void))
        menu.addItem(.separator())
        let calendars = NSMenu()
        var source = ""
        for c in model.calendars {
            if c.source.title != source {
                if !source.isEmpty { calendars.addItem(.separator()) }
                source = c.source.title
                calendars.addItem(.sectionHeader(title: source))
            }
            let item = add(calendars, c.title, #selector(toggleCalendar(_:)))
            item.representedObject = c.calendarIdentifier
            item.state = model.hiddenCalendars.contains(c.calendarIdentifier) ? .off : .on
            let color = c.color ?? .systemBlue
            item.image = NSImage(size: NSSize(width: 9, height: 9), flipped: false) { rect in
                color.setFill()
                NSBezierPath(ovalIn: rect).fill()
                return true
            }
        }
        menu.addItem(withTitle: "Calendars", action: nil, keyEquivalent: "").submenu = calendars
        menu.addItem(.separator())
        let looks = NSMenu()
        let current = !model.sidebar ? 0 : model.barCompact ? 2 : 1
        for (i, title) in ["Desktop widget", "Side bar (left edge)", "Side bar compact (drop)"].enumerated() {
            let item = add(looks, title, #selector(setLook(_:)))
            item.representedObject = i
            item.state = current == i ? .on : .off
        }
        menu.addItem(withTitle: "Look", action: nil, keyEquivalent: "").submenu = looks
        add(menu, "Show tomorrow", #selector(toggleTomorrow)).state = model.showTomorrow ? .on : .off
        add(menu, "Show later days", #selector(toggleLater)).state = model.showLater ? .on : .off
        add(menu, "Date only instead of calendar", #selector(toggleCompact)).state = model.compactDate ? .on : .off
        let styles = NSMenu()
        styles.addItem(.sectionHeader(title: "Fonts"))
        for style in DateStyle.allCases {
            let item = add(styles, style.title, #selector(setDateStyle(_:)))
            item.representedObject = style.rawValue
            item.state = model.dateStyle == style ? .on : .off
        }
        styles.addItem(.separator())
        styles.addItem(.sectionHeader(title: "Languages"))
        for language in DateLanguage.allCases {
            let item = add(styles, language.title, #selector(setDateLanguage(_:)))
            item.representedObject = language.rawValue
            item.state = model.dateLanguage == language ? .on : .off
        }
        menu.addItem(withTitle: "Date font", action: nil, keyEquivalent: "").submenu = styles
        let dateSizes = NSMenu()
        for (title, scale) in [("×1 (standard)", 1.0), ("×1.5", 1.5), ("×2", 2.0)] {
            let item = add(dateSizes, title, #selector(setDateScale(_:)))
            item.representedObject = scale
            item.state = model.dateScale == scale ? .on : .off
        }
        menu.addItem(withTitle: "Date size", action: nil, keyEquivalent: "").submenu = dateSizes
        let widths = NSMenu()
        if model.sidebar {
            for (title, wide) in [("Normal", false), ("Wide", true)] {
                let item = add(widths, title, #selector(setBarWidth(_:)))
                item.representedObject = wide
                item.state = model.barWide == wide ? .on : .off
            }
        } else {
            for (title, scale) in [("×1 (standard)", 1.0), ("×1.2", 1.2), ("×1.5", 1.5)] {
                let item = add(widths, title, #selector(setWidthScale(_:)))
                item.representedObject = scale
                item.state = model.widthScale == scale ? .on : .off
            }
        }
        menu.addItem(withTitle: "Panel width", action: nil, keyEquivalent: "").submenu = widths
        if model.sidebar {
            let delays = NSMenu()
            for (title, seconds) in Model.hideDelays {
                let item = add(delays, title, #selector(setHideDelay(_:)))
                item.representedObject = seconds
                item.state = model.hideDelay == seconds ? .on : .off
            }
            menu.addItem(withTitle: "Hide after", action: nil, keyEquivalent: "").submenu = delays
        }
        if model.sidebar && model.barCompact {
            let shapes = NSMenu()
            for (title, brow) in [("Drop", false), ("Brow", true)] {
                let item = add(shapes, title, #selector(setShape(_:)))
                item.representedObject = brow
                item.state = model.barBrow == brow ? .on : .off
            }
            menu.addItem(withTitle: "Closed shape", action: nil, keyEquivalent: "").submenu = shapes
        }
        add(menu, "Application row", #selector(toggleAppRow)).state = model.showApps ? .on : .off
        add(menu, "File shelf", #selector(toggleShelf)).state = model.showShelf ? .on : .off
        add(menu, "Device batteries", #selector(toggleBatteries)).state = model.showBatteries ? .on : .off
        let sizes = NSMenu()
        for (title, scale) in [("Small", 1.0), ("Medium", 1.5), ("Large", 2.0)] {
            let item = add(sizes, title, #selector(setBatteryScale(_:)))
            item.representedObject = scale
            item.state = model.batteryScale == scale ? .on : .off
        }
        menu.addItem(withTitle: "Battery size", action: nil, keyEquivalent: "").submenu = sizes
        let colors = NSMenu()
        for color in BatteryColor.allCases {
            let item = add(colors, color.title, #selector(setBatteryColor(_:)))
            item.representedObject = color.rawValue
            item.state = model.batteryColor == color ? .on : .off
            item.image = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
                color.nsColor.setFill()
                NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3).fill()
                return true
            }
        }
        menu.addItem(withTitle: "Battery and bar colour", action: nil, keyEquivalent: "").submenu = colors
        let panels = NSMenu()
        for color in PanelColor.allCases {
            let item = add(panels, color.title, #selector(setPanelColor(_:)))
            item.representedObject = color.rawValue
            item.state = model.panelColor == color ? .on : .off
            item.image = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
                color.swatch.setFill()
                NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3).fill()
                return true
            }
        }
        menu.addItem(withTitle: "Panel colour", action: nil, keyEquivalent: "").submenu = panels
        menu.addItem(.separator())
        add(menu, "Reminder pop-ups", #selector(toggleAlerts)).state = model.showAlerts ? .on : .off
        add(menu, "Reminder sound", #selector(toggleAlertSound)).state = model.alertSound ? .on : .off
        add(menu, "Test reminder", #selector(testAlert))
        add(menu, "New event…", #selector(newEvent))
        add(menu, "New countdown…", #selector(editCountdown))
        add(menu, "All countdowns…", #selector(showList))
        add(menu, "Open Calendar", #selector(openCalendarApp))
        menu.addItem(.separator())
        add(menu, "Launch at login", #selector(toggleLogin)).state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        addUpdateItems(to: menu)
        add(menu, "Quit", #selector(quit))
        return menu
    }

    @objc func toggleCalendar(_ item: NSMenuItem) { model.toggleCalendar(item.representedObject as! String) }
    @objc func toggleTomorrow() { model.showTomorrow.toggle() }
    @objc func toggleLater() { model.showLater.toggle() }
    @objc func setDateStyle(_ item: NSMenuItem) {
        model.dateStyle = DateStyle(rawValue: item.representedObject as! String)!
        model.compactDate = true
    }
    @objc func setDateLanguage(_ item: NSMenuItem) {
        model.dateLanguage = DateLanguage(rawValue: item.representedObject as! String)!
        model.compactDate = true
    }
    @objc func setDateScale(_ item: NSMenuItem) {
        model.dateScale = item.representedObject as! Double
        model.compactDate = true
    }
    @objc func toggleCompact() { model.compactDate.toggle() }
    @objc func setBatteryScale(_ item: NSMenuItem) { model.batteryScale = item.representedObject as! Double }
    @objc func setBatteryColor(_ item: NSMenuItem) { model.batteryColor = BatteryColor(rawValue: item.representedObject as! String)! }
    @objc func setPanelColor(_ item: NSMenuItem) {
        closeDrawers()
        model.panelColor = PanelColor(rawValue: item.representedObject as! String)!
    }
    @objc func setWidthScale(_ item: NSMenuItem) { model.widthScale = item.representedObject as! Double }
    @objc func setShape(_ item: NSMenuItem) { model.barBrow = item.representedObject as! Bool }
    @objc func setHideDelay(_ item: NSMenuItem) { model.hideDelay = item.representedObject as! Double }
    @objc func setBarWidth(_ item: NSMenuItem) {
        closeDrawers()
        model.barWide = item.representedObject as! Bool
        placeBar()
    }
    @objc func setLook(_ item: NSMenuItem) {
        let look = item.representedObject as! Int
        model.barCompact = look == 2
        model.sidebar = look != 0
        applyMode()
    }
    @objc func toggleAlerts() { model.showAlerts.toggle() }
    @objc func toggleAlertSound() { model.alertSound.toggle() }
    @objc func toggleAppRow() { model.showApps.toggle() }
    @objc func toggleShelf() { model.showShelf.toggle() }
    @objc func toggleBatteries() { model.showBatteries.toggle() }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    /// A click on the same button again hides its window.
    private func isShowing(_ what: Drawer) -> Bool {
        guard let editor, editor.isVisible, !editor.closing else { return false }
        return drawer == what
    }

    func toggleCountdown() {
        if isShowing(.countdown) { editor?.dismiss() } else { editCountdown() }
    }

    func toggleAddEvent() {
        if isShowing(.event) { editor?.dismiss() } else { newEvent() }
    }

    func toggleList() {
        if isShowing(.list) { editor?.dismiss() } else { showList() }
    }

    func toggleApps() {
        if isShowing(.apps) { editor?.dismiss() } else { showApps() }
    }

    /// `back`: the list was opened from the settings, which return once it is closed.
    private func showApps(back: Bool = false) {
        closeDrawers()
        let picker = AppPicker(model: model, close: { [weak self] in
            self?.editor?.dismiss()
            if back {
                DispatchQueue.main.asyncAfter(deadline: .now() + EditorPanel.closeTime + 0.05) { self?.showSettings(page: 4) }
            }
        })
        drawer = .apps
        editor = openDrawer(picker, at: "apps")
    }

    func toggleSettings() {
        if isShowing(.settings) { editor?.dismiss() } else { showSettings() }
    }

    @objc func showSettings() { showSettings(page: 0) }

    private func showSettings(page: Int) {
        closeDrawers()
        var view = SettingsView(model: model, page: page)
        view.close = { [weak self] in self?.editor?.dismiss() }
        view.testReminder = { [weak self] in self?.editor?.dismiss(); self?.testAlert() }
        view.checkUpdates = { [weak self] in self?.checkForUpdates(asked: true) }
        view.quit = { [weak self] in self?.quit() }
        view.addApp = { [weak self] in self?.showApps(back: true) }
        // These two move the panel itself, so the window comes out again next to it.
        view.setLook = { [weak self] look in
            guard let self else { return }
            self.model.barCompact = look == 2
            self.model.sidebar = look != 0
            self.applyMode()
            self.reopenSettings()
        }
        view.setBarWide = { [weak self] wide in
            self?.closeDrawers()
            self?.model.barWide = wide
            self?.placeBar()
            self?.reopenSettings()
        }
        view.setWidth = { [weak self] scale in
            self?.closeDrawers()
            self?.model.widthScale = scale
            self?.reopenSettings()
        }
        drawer = .settings
        editor = openDrawer(view, at: "settings")
    }

    private func reopenSettings() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.showSettings(page: 0) }
    }

    @objc func showList() {
        closeDrawers()
        let rows = min(max(model.countdowns.count, 1), 6)
        let list = CountdownList(model: model, width: 300, height: CGFloat(rows) * CountdownList.rowHeight,
                                 close: { [weak self] in self?.editor?.dismiss() },
                                 add: { [weak self] in self?.countdownSpot = "list"; self?.edit(nil) },
                                 edit: { [weak self] c in self?.countdownSpot = "list"; self?.edit(c) })
        drawer = .list
        editor = openDrawer(list, at: "list")
    }

    private func editEvent(_ event: Event) {
        guard let (old, repeats) = model.draft(event) else { return }
        closeDrawers()
        let form = AddEventForm(width: 320, accent: Color(nsColor: model.batteryColor.nsColor),
                                calendars: model.writableCalendars, calendarID: old.calendarID,
                                original: old, repeats: repeats,
                                delete: { [weak self] following in
                                    do { try self?.model.delete(event, following: following) }
                                    catch { return error.localizedDescription }
                                    self?.editor?.dismiss()
                                    return nil
                                },
                                close: { [weak self] in self?.editor?.dismiss() }) { [weak self] new, following in
            do { try self?.model.update(event, from: old, to: new, following: following) }
            catch { return error.localizedDescription }
            self?.editor?.dismiss()
            return nil
        }
        drawer = .event
        editor = openDrawer(form, at: "event " + event.id)
    }

    @objc func newEvent() {
        closeDrawers()
        let form = AddEventForm(width: 320, accent: Color(nsColor: model.batteryColor.nsColor),
                                calendars: model.writableCalendars, calendarID: model.preferredCalendarID,
                                close: { [weak self] in self?.editor?.dismiss() }) { [weak self] new, _ in
            do { try self?.model.add(new) } catch { return error.localizedDescription }
            self?.editor?.dismiss()
            return nil
        }
        drawer = .event
        editor = openDrawer(form, at: "add")
    }

    private func closeDrawers() {
        editor?.close()
        reminder?.close()
        setLifted(false, duration: 0)
    }

    /// A new countdown; existing ones are edited from the list.
    @objc func editCountdown() {
        countdownSpot = "countdown"
        edit(nil)
    }

    private func edit(_ existing: Countdown?) {
        closeDrawers()
        drawer = .countdown
        let tomorrow = model.cal.date(byAdding: .day, value: 1, to: model.cal.startOfDay(for: Date()))!
        let view = CountdownEditor(title: existing?.title ?? "", date: existing?.date ?? tomorrow, width: max(300, model.width - 24),
                                   accent: Color(nsColor: model.batteryColor.nsColor), holidays: model.holidays(), existing: existing,
                                   close: { [weak self] in self?.editor?.dismiss() }) { [weak self] value in
            if let value { self?.model.save(value) } else if let existing { self?.model.remove(existing.id) }
            self?.editor?.dismiss()
        }
        editor = openDrawer(view, at: countdownSpot)
    }

    /// Slides a view out from under the panel (or out of its side) and lifts the panel a little.
    private func openDrawer(_ view: some View, at name: String, takesKeyboard: Bool = true) -> EditorPanel {
        let size = Hosting(rootView: view).fittingSize
        let w = EditorPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        w.takesKeyboard = takesKeyboard
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        // One step above the side bar, so a click on the bar never puts the window behind it.
        w.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        w.isReleasedWhenClosed = false
        w.hidesOnDeactivate = false
        w.onDismiss = { [weak self] in self?.setLifted(false, duration: EditorPanel.closeTime) }
        // From the side bar the window comes out to the right of the opened panel, never over it: open it first,
        // whatever state it was in (the pointer may be elsewhere, or the bar just changed its look).
        if model.sidebar && takesKeyboard {
            let s = barScreen
            panel.setFrame(NSRect(x: s.minX, y: s.minY, width: SidebarView.wide, height: s.height), display: true)
            panel.ignoresMouseEvents = false
            awaySince = nil
            model.barOpen = true
            model.barNear = true
        }
        let screen = (panel.screen ?? NSScreen.screens[0]).visibleFrame
        // What is visible of the panel: the window minus its empty strip on top, raised.
        let lift = model.sidebar ? 0 : Model.lift
        var raised = panel.frame
        raised.size.height -= lift
        raised.origin.y += lift
        // The button on screen, with the panel already raised.
        let spot = ButtonSpots.frames[name] ?? CGRect(x: raised.width - 46, y: 22, width: 30, height: 30)
        var button = NSRect(x: panel.frame.minX + spot.minX, y: panel.frame.maxY - spot.maxY + lift,
                            width: spot.width, height: spot.height)
        if model.sidebar && model.barCompact && !model.barOpen {
            // Nothing but the drop is there: come out of it.
            raised = NSRect(x: screen.minX, y: screen.minY, width: Morph.size(swell: 0).width, height: screen.height)
            button = NSRect(x: screen.minX, y: dropY - 28, width: 18, height: 56)
        }
        w.setFrameOrigin(Self.sideOrigin(panel: raised, button: button, screen: screen, size: size))
        editor = w
        if takesKeyboard { NSApp.activate(ignoringOtherApps: true) }
        setLifted(true, duration: EditorPanel.openTime)
        w.present(AnyView(view), from: raised, button: button)
        return w
    }

    // MARK: reminders

    private func checkAlerts() {
        let now = Date()
        if model.showAlerts {
            for e in model.events {
                // Anything older than five minutes was missed while asleep: skip it.
                if e.alerts.contains(where: { $0 > lastCheck && $0 <= now && now.timeIntervalSince($0) < 300 }) { queue.append((e, false)) }
            }
            // Countdowns that reached zero since the last look, also while the Mac was asleep.
            for c in model.countdowns where c.date > lastCheck && c.date <= now {
                queue.append((Event(title: c.title, location: nil, start: c.date, end: c.date, allDay: false,
                                    color: model.batteryColor.nsColor), true))
            }
        }
        lastCheck = now
        // One at a time, and never on top of the countdown settings.
        if !queue.isEmpty && reminder?.isVisible != true && editor?.isVisible != true && model.dropAlert == nil {
            let next = queue.removeFirst()
            show(next.event, countdownDone: next.countdownDone)
        }
    }

    private func show(_ event: Event, countdownDone: Bool) {
        if model.sidebar && model.barCompact && !model.barOpen {
            showInDrop(event, countdownDone: countdownDone)
            return
        }
        let card = AlertCard(event: event, width: max(300, model.width - 24),
                             accent: Color(nsColor: model.batteryColor.nsColor),
                             countdownDone: countdownDone,
                             close: { [weak self] in self?.reminder?.dismiss() })
        // Each comes out where it belongs: a countdown by its square, a reminder by the "+".
        let w = openDrawer(card, at: countdownDone ? "countdown" : "add", takesKeyboard: false)
        reminder = w
        if model.alertSound { NSSound(named: "Glass")?.play() }
        DispatchQueue.main.asyncAfter(deadline: .now() + EditorPanel.openTime + AlertCard.seconds) { [weak w] in
            // A window already closed by hand must not lower a panel lifted for something else.
            if let w, w.isVisible { w.dismiss() }
        }
    }

    /// Compact bar: the drop on the edge stretches into the notification and back.
    private func showInDrop(_ event: Event, countdownDone: Bool) {
        let width: CGFloat = 320
        let card = AlertCard(event: event, width: width, accent: Color(nsColor: model.batteryColor.nsColor),
                             countdownDone: countdownDone, bare: true)
        let size = CGSize(width: width, height: Hosting(rootView: card).fittingSize.height)
        model.dropAlert = .init(event: event, countdownDone: countdownDone, size: size)
        // One step later, so that the flow starts from the drop.
        DispatchQueue.main.async { [weak self] in self?.model.dropAlertOut = true }
        if model.alertSound { NSSound(named: "Glass")?.play() }
        dropAlertNumber += 1
        let number = dropAlertNumber
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55 + AlertCard.seconds) { [weak self] in
            if self?.dropAlertNumber == number { self?.closeDropAlert() }
        }
    }

    private func closeDropAlert() {
        guard model.dropAlertOut else { return }
        model.dropAlertOut = false
        panel.ignoresMouseEvents = true
        let number = dropAlertNumber
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            if self?.dropAlertNumber == number { self?.model.dropAlert = nil }
        }
    }

    @objc func testAlert() {
        let now = Date()
        let next = model.events.first { !$0.allDay && $0.start > now }
        queue.append((next ?? Event(title: "Test reminder", location: nil, start: now.addingTimeInterval(900),
                                    end: now.addingTimeInterval(4500), allDay: false, color: .systemOrange), false))
    }

    func setLifted(_ up: Bool, duration: TimeInterval) {
        model.liftDuration = duration
        model.lifted = up
    }

    /// Beside the panel, level with the button (never sticking out above or below the panel):
    /// to the right if it fits, else to the left.
    static func sideOrigin(panel: NSRect, button: NSRect, screen: NSRect, size: NSSize, gap: CGFloat = 8) -> NSPoint {
        var y = button.midY - size.height / 2
        y = min(max(y, panel.minY), panel.maxY - size.height)   // a taller window hangs from the panel's top
        y = max(screen.minY, min(y, screen.maxY - size.height))
        if panel.maxX + gap + size.width <= screen.maxX { return NSPoint(x: panel.maxX + gap, y: y) }
        if panel.minX - gap - size.width >= screen.minX { return NSPoint(x: panel.minX - gap - size.width, y: y) }
        return editorOrigin(panel: panel, screen: screen, size: size)
    }

    /// Under the panel if it fits, else to its right, else to its left, level with the panel's bottom.
    static func editorOrigin(panel: NSRect, screen: NSRect, size: NSSize, gap: CGFloat = 8) -> NSPoint {
        let x = max(screen.minX, min(panel.midX - size.width / 2, screen.maxX - size.width))
        if panel.minY - gap - size.height >= screen.minY { return NSPoint(x: x, y: panel.minY - gap - size.height) }
        let y = max(screen.minY, min(panel.minY, screen.maxY - size.height))
        if panel.maxX + gap + size.width <= screen.maxX { return NSPoint(x: panel.maxX + gap, y: y) }
        if panel.minX - gap - size.width >= screen.minX { return NSPoint(x: panel.minX - gap - size.width, y: y) }
        return NSPoint(x: x, y: y)
    }

    @objc func openCalendarApp() { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app")) }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func toggleLogin() {
        let s = SMAppService.mainApp
        do { if s.status == .enabled { try s.unregister() } else { try s.register() } }
        catch { NSAlert(error: error).runModal() }
    }

    // Without an Edit menu Cmd+V / Cmd+A do nothing in the text field.
    private func installEditMenu() {
        let main = NSMenu(), item = NSMenuItem(), edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        item.submenu = edit
        main.addItem(item)
        NSApp.mainMenu = main
    }
}

func option(_ args: [String], _ name: String) -> String? {
    args.firstIndex(of: name).flatMap { args.count > $0 + 1 ? args[$0 + 1] : nil }
}

MainActor.assumeIsolated {
    DateStyle.registerFonts()
    let args = CommandLine.arguments
    if let i = args.firstIndex(of: "--snapshot"), args.count > i + 1 {
        // Demo data only: renders the panel to a PNG without calendar access.
        _ = NSApplication.shared
        // Argument domain lives in memory only: a snapshot never changes the saved options.
        UserDefaults.standard.setVolatileDomain(["compactDate": args.contains("--compact"), "showTomorrow": true, "showLater": true, "showBatteries": true, "dateStyle": option(args, "--style") ?? "standard", "dateLanguage": option(args, "--language") ?? "english", "dateScale": Double(option(args, "--date-scale") ?? "") ?? 1, "widthScale": args.contains("--wide") ? 1.5 : 1.0, "panelColor": option(args, "--panel-color") ?? "standard", "batteryColor": "mint", "batteryScale": args.contains("--large") ? 2.0 : args.contains("--small") ? 1.0 : 1.5],
                                                forName: UserDefaults.argumentDomain)
        let model = Model()
        model.fillDemo()
        if args.contains("--six") { model.devices += model.devices.prefix(2) }
        model.now = model.now.addingTimeInterval(args.contains("--compact") ? 4 * 3600 : 2 * 3600)
        let renderer = ImageRenderer(content: PanelView(model: model))
        renderer.scale = 2
        let rep = NSBitmapImageRep(cgImage: renderer.cgImage!)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[i + 1]))
        exit(0)
    }
    if let out = option(args, "--snapshot-editor") {
        _ = NSApplication.shared
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23, minute: 0))!
        let host = NSHostingView(rootView: CountdownEditor(title: "New Year", date: day, width: 384, accent: Color(nsColor: BatteryColor.mint.nsColor),
                                                           holidays: [("Christmas Eve", day)]) { _ in })
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
        exit(0)
    }
    if let out = option(args, "--snapshot-alert") {
        _ = NSApplication.shared
        let start = Date().addingTimeInterval(900)
        let event = Event(title: "Dance class", location: "City studio", start: start, end: start, allDay: false, color: .systemOrange)
        let host = NSHostingView(rootView: AlertCard(event: event, width: 360, accent: Color(nsColor: BatteryColor.mint.nsColor)))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(3))
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
        exit(0)
    }
    if let out = option(args, "--snapshot-add") {
        _ = NSApplication.shared
        let form = AddEventForm(width: 320, accent: Color(nsColor: BatteryColor.mint.nsColor),
                                calendars: [CalendarChoice(id: "1", title: "Home", account: "iCloud", accountID: "a", color: .systemOrange)], calendarID: "1") { _, _ in nil }
        let host = NSHostingView(rootView: form)
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
        exit(0)
    }
    if let out = option(args, "--snapshot-drop") {
        _ = NSApplication.shared
        let shape = DropShape(side: .right, card: CGSize(width: 200, height: 260), gap: 8, anchor: 110, mouth: 30)
        let card = RoundedRectangle(cornerRadius: 22).fill(Color(red: 0.09, green: 0.10, blue: 0.13))
            .overlay(Text("New event").foregroundStyle(.white))
        let frames = HStack(spacing: 14) {
            ForEach([0.15, 0.4, 0.6, 0.75, 0.85, 1.0], id: \.self) { p in
                HStack(spacing: 0) {
                    UnevenRoundedRectangle(topTrailingRadius: 22).fill(Color(red: 0.09, green: 0.10, blue: 0.13)).frame(width: 40, height: 260)
                    card.modifier(Liquid(progress: p, shape: shape))
                }
            }
        }
        .padding(16).background(Color(red: 0.55, green: 0.65, blue: 0.8))
        let renderer = ImageRenderer(content: frames)
        renderer.scale = 1
        let rep = NSBitmapImageRep(cgImage: renderer.cgImage!)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
        exit(0)
    }
    if let out = option(args, "--snapshot-settings") {
        _ = NSApplication.shared
        let model = Model()
        model.fillDemo()
        let host = NSHostingView(rootView: SettingsView(model: model, page: Int(option(args, "--page") ?? "") ?? 0))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
        exit(0)
    }
    if let out = option(args, "--snapshot-shelf") {
        _ = NSApplication.shared
        UserDefaults.standard.setVolatileDomain(["shelf": ["/System/Applications/Calendar.app", "/System/Applications/Notes.app", "/System/Library/CoreServices/Finder.app"]],
                                                forName: UserDefaults.argumentDomain)
        let model = Model()
        let host = NSHostingView(rootView: ShelfView(model: model, width: 330).padding(16).frame(width: 362)
            .background(PanelColor.standard.solid).foregroundStyle(.white).environment(\.colorScheme, .dark))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
        exit(0)
    }
    if let out = option(args, "--snapshot-shelfcard") {
        _ = NSApplication.shared
        UserDefaults.standard.setVolatileDomain(["shelf": ["/System/Applications/Calendar.app", "/System/Applications/Notes.app"], "showShelf": true, "panelColor": "standard"],
                                                forName: UserDefaults.argumentDomain)
        let model = Model()
        model.barCompact = true
        model.shelfShape = true
        model.shelfCard = true
        let host = NSHostingView(rootView: SidebarView(model: model, height: 320).frame(width: SidebarView.wide, height: 320)
            .background(Color(red: 0.55, green: 0.65, blue: 0.8)))
        host.frame = NSRect(x: 0, y: 0, width: SidebarView.wide, height: 320)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
        exit(0)
    }
    if let out = option(args, "--snapshot-apps") {
        _ = NSApplication.shared
        UserDefaults.standard.setVolatileDomain(["apps": ["Calendar", "Notes", "Mail", "Maps", "Music", "Photos"].map { "/System/Applications/\($0).app" }, "panelColor": "standard", "appSize": Double(option(args, "--app-size") ?? "") ?? 62],
                                                forName: UserDefaults.argumentDomain)
        let model = Model()
        let both = VStack(spacing: 16) {
            AppsRow(model: model).frame(width: 330).padding(16).background(PanelColor.standard.solid)
                .foregroundStyle(.white).environment(\.colorScheme, .dark)
            SettingsView(model: model, page: 4)
        }
        let host = NSHostingView(rootView: both)
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
        exit(0)
    }
    if let out = option(args, "--snapshot-list") {
        _ = NSApplication.shared
        let model = Model()
        model.fillDemo()
        let at = { (days: Double) in model.now.addingTimeInterval(days * 86400) }
        model.countdowns = [Countdown(title: "New Year's Eve", date: at(8.5), start: at(-3)),
                            Countdown(title: "Vacation", date: at(42), start: at(-10)),
                            Countdown(title: "Project deadline", date: at(-0.01), start: at(-0.02))]
        let host = NSHostingView(rootView: CountdownList(model: model, width: 300, height: 3 * CountdownList.rowHeight))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
        exit(0)
    }
    if let out = option(args, "--snapshot-bar") {
        _ = NSApplication.shared
        let thin = Model(), open = Model()
        for m in [thin, open] {
            m.fillDemo()
            m.now = m.now.addingTimeInterval(2 * 3600)
        }
        open.barOpen = true
        thin.barCompact = args.contains("--compact-bar")
        open.barCompact = thin.barCompact
        if let stages = option(args, "--snapshot-drop-stages") {
            let row = HStack(spacing: 24) {
                ForEach(Array([(0.0, 0.0, 0.0), (0, 1, -55), (0, 1, 0), (0, 1, 55), (0.35, 1, 0), (1, 1, 0)].enumerated()), id: \.offset) { _, v in
                    Morph(open: v.0, swell: v.1, bend: v.2, brow: args.contains("--brow")).fill(Color(red: 0.09, green: 0.10, blue: 0.13)).frame(width: SidebarView.wide, height: 700)
                }
            }
            .padding(20).background(Color(red: 0.55, green: 0.65, blue: 0.8))
            let r = ImageRenderer(content: row)
            try! NSBitmapImageRep(cgImage: r.cgImage!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: stages))
        }
        let both = HStack(alignment: .top, spacing: 40) {
            SidebarView(model: thin, height: 900).frame(width: SidebarView.thin(compact: thin.barCompact), height: 900)
            SidebarView(model: open, height: 900).frame(width: SidebarView.wide, height: 900)
        }
        .padding(20).background(Color(red: 0.55, green: 0.65, blue: 0.8))
        let renderer = ImageRenderer(content: both)
        renderer.scale = 1.5
        let rep = NSBitmapImageRep(cgImage: renderer.cgImage!)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
        exit(0)
    }
    if args.contains("--dump-menu") {
        _ = NSApplication.shared
        for item in AppDelegate().buildMenu().items where !item.isSeparatorItem {
            print(item.title, item.submenu.map { "→ " + $0.items.map(\.title).joined(separator: ", ") } ?? "")
        }
        exit(0)
    }
    if args.contains("--enable-login") {
        do { try SMAppService.mainApp.register() } catch { print(error) }
        print(SMAppService.mainApp.status == .enabled ? "login: enabled" : "login: not enabled")
        exit(0)
    }
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
