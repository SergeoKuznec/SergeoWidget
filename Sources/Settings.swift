import ServiceManagement
import SwiftUI

/// A square switch: tap it, or drag the knob across.
struct SquareSwitch: View {
    let on: Bool
    let accent: Color
    let toggle: () -> Void

    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(on ? accent : Color.primary.opacity(0.16))
            .frame(width: 38, height: 22)
            .overlay(alignment: on ? .trailing : .leading) {
                RoundedRectangle(cornerRadius: 4).fill(.white).shadow(radius: 1).frame(width: 18, height: 18).padding(2)
            }
            .animation(.easeInOut(duration: 0.18), value: on)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onEnded { drag in
                let moved = drag.translation.width
                if abs(moved) < 6 || (moved > 0) != on { toggle() }
            })
    }
}

/// Everything from the right-click menu in one window that stays open while it is being changed.
struct SettingsView: View {
    @ObservedObject var model: Model
    var setLook: (Int) -> Void = { _ in }
    var setWidth: (Double) -> Void = { _ in }
    var setBarWide: (Bool) -> Void = { _ in }
    var testReminder: () -> Void = {}
    var checkUpdates: () -> Void = {}
    var quit: () -> Void = {}
    var close: () -> Void = {}
    var addApp: () -> Void = {}
    @State var page = 0
    @State private var changes = 0   // redraws what the model does not publish

    static let size = CGSize(width: 400, height: 590)
    private var accent: Color { Color(nsColor: model.batteryColor.nsColor) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FormHeader(title: "Settings", close: close)
            tabs(["View", "Date", "Colours", "Calendars", "Apps", "More"])
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    switch page {
                    case 0: view
                    case 1: date
                    case 2: colours
                    case 3: calendars
                    case 4: apps
                    default: more
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(changes)
            }
        }
        .padding(16)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .background(PanelBackground(color: model.panelColor))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.primary.opacity(0.10)))
        .foregroundStyle(model.panelColor.text)
        .environment(\.colorScheme, model.panelColor.scheme)
    }

    @ViewBuilder private var view: some View {
        heading("Look")
        chips([("Widget", 0), ("Side bar", 1), ("Drop", 2)],
              selected: !model.sidebar ? 0 : model.barCompact ? 2 : 1, pick: setLook)
        heading("Panel width")
        if model.sidebar {
            chips([("Normal", false), ("Wide", true)], selected: model.barWide, pick: setBarWide)
            if model.barCompact {
                heading("Closed shape")
                chips([("Drop", false), ("Brow", true)], selected: model.barBrow) { model.barBrow = $0 }
            }
            heading("Hide when the pointer leaves")
            chips(Model.hideDelays, selected: model.hideDelay) { model.hideDelay = $0; changes += 1 }
        } else {
            chips([("×1", 1.0), ("×1.2", 1.2), ("×1.5", 1.5)], selected: model.widthScale, pick: setWidth)
        }
        row("Show tomorrow", model.showTomorrow) { model.showTomorrow.toggle() }
        row("Show later days", model.showLater) { model.showLater.toggle() }
        row("Device batteries", model.showBatteries) { model.showBatteries.toggle() }
        row("File shelf", model.showShelf) { model.showShelf.toggle() }
        heading("Battery size")
        chips([("Small", 1.0), ("Medium", 1.5), ("Large", 2.0)], selected: model.batteryScale) { model.batteryScale = $0 }
    }

    @ViewBuilder private var date: some View {
        row("Date only instead of calendar", model.compactDate) { model.compactDate.toggle() }
        heading("Date size")
        chips([("×1", 1.0), ("×1.5", 1.5), ("×2", 2.0)], selected: model.dateScale) {
            model.dateScale = $0
            model.compactDate = true
        }
        heading("Font")
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], spacing: 6) {
            ForEach(DateStyle.allCases, id: \.self) { style in
                chip(style.title, on: model.dateStyle == style) {
                    model.dateStyle = style
                    model.compactDate = true
                }
            }
        }
        heading("Language")
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], spacing: 6) {
            ForEach(DateLanguage.allCases, id: \.self) { language in
                chip(language.title, on: model.dateLanguage == language) {
                    model.dateLanguage = language
                    model.compactDate = true
                }
            }
        }
    }

    @ViewBuilder private var colours: some View {
        heading("Panel colour")
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], spacing: 6) {
            ForEach(PanelColor.allCases, id: \.self) { c in
                swatch(c.title, c.swatch, on: model.panelColor == c) { model.panelColor = c }
            }
        }
        heading("Opacity \(Int((model.panelOpacity * 100).rounded()))%")
        HStack(spacing: 10) {
            Slider(value: Binding(get: { model.panelOpacity }, set: { model.panelOpacity = $0 }), in: PanelColor.opacityRange)
                .tint(accent)
            chip("Reset", on: false) {
                UserDefaults.standard.removeObject(forKey: model.panelColor.opacityKey)
                model.panelOpacity = model.panelColor.defaultOpacity
            }
            .frame(width: 70)
        }
        heading("Battery and bar colour")
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], spacing: 6) {
            ForEach(BatteryColor.allCases, id: \.self) { c in
                swatch(c.title, c.nsColor, on: model.batteryColor == c) { model.batteryColor = c }
            }
        }
    }

    /// Grouped by account, so that calendars with the same name can be told apart.
    @ViewBuilder private var calendars: some View {
        let all = model.calendars
        let accounts = all.map(\.source.sourceIdentifier).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        ForEach(accounts, id: \.self) { account in
            let own = all.filter { $0.source.sourceIdentifier == account }
            heading(own.first?.source.title ?? "", uppercase: false)
                .padding(.top, account == accounts.first ? 0 : 6)
            ForEach(own, id: \.calendarIdentifier) { c in
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 3).fill(Color(nsColor: c.color ?? .systemBlue)).frame(width: 10, height: 10)
                    row(c.title, !model.hiddenCalendars.contains(c.calendarIdentifier)) {
                        model.toggleCalendar(c.calendarIdentifier)
                        changes += 1
                    }
                }
            }
        }
    }

    @ViewBuilder private var apps: some View {
        row("Application row", model.showApps) { model.showApps.toggle() }
        heading("Icon size")
        chips(Model.appSizes, selected: model.appSize) { model.appSize = $0 }
        heading("Programs \(model.apps.count) of \(AppsRow.places)")
        ForEach(Array(model.apps.enumerated()), id: \.element) { i, path in
            HStack(spacing: 8) {
                Image(nsImage: AppList.icon(path)).resizable().frame(width: 28, height: 28)
                Text(AppList.name(path)).font(.system(size: 13)).lineLimit(1)
                Spacer(minLength: 8)
                small("chevron.up", enabled: i > 0) { model.apps.swapAt(i, i - 1) }
                small("chevron.down", enabled: i < model.apps.count - 1) { model.apps.swapAt(i, i + 1) }
                small("trash", enabled: true) { model.apps.remove(at: i) }
            }
        }
        if model.apps.count < AppsRow.places {
            chip("+ Add application", on: false, action: addApp)
        }
        Text("The second row appears with the sixth program, the third when both are full.").font(.system(size: 11)).opacity(PanelColor.faded(0.5))
    }

    private func small(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Image(systemName: icon).font(.system(size: 11, weight: .semibold))
            .frame(width: 26, height: 26)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.08)))
            .opacity(enabled ? 1 : 0.25)
            .contentShape(Rectangle())
            .onTapGesture { if enabled { action() } }
    }

    @ViewBuilder private var more: some View {
        row("Reminder pop-ups", model.showAlerts) { model.showAlerts.toggle() }
        row("Reminder sound", model.alertSound) { model.alertSound.toggle() }
        row("Launch at login", SMAppService.mainApp.status == .enabled) {
            let service = SMAppService.mainApp
            do { if service.status == .enabled { try service.unregister() } else { try service.register() } }
            catch { NSAlert(error: error).runModal() }
            changes += 1
        }
        row("Check for updates automatically", Updater.checksAutomatically) {
            Updater.checksAutomatically.toggle()
            changes += 1
        }
        HStack(spacing: 6) {
            chip("Test reminder", on: false, action: testReminder)
            chip("Check for updates", on: false, action: checkUpdates)
        }
        chip("Quit SergeoWidget", on: false, action: quit)
        Text("Version \(Updater.currentVersion ?? "")").font(.system(size: 11)).opacity(PanelColor.faded(0.5))
    }

    private func heading(_ text: String, uppercase: Bool = true) -> some View {
        Text(uppercase ? text.uppercased() : text).font(.system(size: 11, weight: .semibold)).opacity(PanelColor.faded(0.55)).lineLimit(1)
    }

    private func row(_ title: String, _ on: Bool, toggle: @escaping () -> Void) -> some View {
        HStack {
            Text(title).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 8)
            SquareSwitch(on: on, accent: accent, toggle: toggle)
        }
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity).padding(.vertical, 6).padding(.horizontal, 4)
            .foregroundStyle(on ? Color.black : Color.primary)
            .background(RoundedRectangle(cornerRadius: 8).fill(on ? accent : Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
    }

    /// The pages. One letter size for all of them, chosen so that the longest name fits without shrinking.
    private func tabs(_ titles: [String]) -> some View {
        HStack(spacing: 4) {
            ForEach(titles.indices, id: \.self) { i in
                Text(titles[i]).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
                    .frame(maxWidth: .infinity).frame(height: 28)
                    .foregroundStyle(page == i ? Color.black : Color.primary)
                    .background(RoundedRectangle(cornerRadius: 8).fill(page == i ? accent : Color.primary.opacity(0.08)))
                    .contentShape(Rectangle())
                    .onTapGesture { page = i }
            }
        }
    }

    private func chips<V: Equatable>(_ items: [(String, V)], selected: V, pick: @escaping (V) -> Void) -> some View {
        HStack(spacing: 6) {
            ForEach(items.indices, id: \.self) { i in
                chip(items[i].0, on: items[i].1 == selected) { pick(items[i].1) }
            }
        }
    }

    private func swatch(_ title: String, _ color: NSColor, on: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 4).fill(Color(nsColor: color)).frame(width: 14, height: 14)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(0.35)))
            Text(title).font(.system(size: 12)).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(on ? 0.14 : 0.05)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(on ? accent : .clear, lineWidth: 1.5))
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }
}

/// The gear in the panel's header.
struct GearSquare: View {
    let action: () -> Void

    var body: some View {
        ZStack {
            SquareGauge(radius: 8).stroke(Color.primary.opacity(0.14), lineWidth: 2.5)
            Image(systemName: "gearshape").font(.system(size: 13, weight: .semibold))
        }
        .frame(width: 30, height: 30)
        .spot("settings")
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .help("Settings")
    }
}
