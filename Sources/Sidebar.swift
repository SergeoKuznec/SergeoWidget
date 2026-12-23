import SwiftUI

/// The second look: a thin strip on the left edge of the screen that opens on hover.
struct SidebarView: View {
    @ObservedObject var model: Model
    let height: CGFloat
    var editCountdown: () -> Void = {}
    var showCountdowns: () -> Void = {}
    var addEvent: () -> Void = {}
    var openCalendar: () -> Void = {}
    var closeAlert: () -> Void = {}
    var openSettings: () -> Void = {}
    var addApp: () -> Void = {}

    static func thin(compact: Bool) -> CGFloat { compact ? 40 : 64 }
    private var thin: CGFloat { Self.thin(compact: model.barCompact) }
    /// The speeds and curves of SergeoStat's drop, so that the two move alike.
    static let openTime = 0.9, closeTime = 0.6
    static func flow(_ opening: Bool) -> Animation {
        opening ? .timingCurve(0.35, 0.1, 0.25, 1, duration: openTime) : .timingCurve(0.45, 0, 0.55, 1, duration: closeTime)
    }
    /// The opened panel: the usual width, or one that reaches further, up to where a window's content
    /// begins beside a side column.
    static var wide: CGFloat { UserDefaults.standard.bool(forKey: "barWide") ? 378 : 330 }

    private var accent: Color { Color(nsColor: model.batteryColor.nsColor) }

    var body: some View {
        Group {
            if model.barCompact { drop } else { bar }
        }
        .foregroundStyle(model.panelColor.text)
        .environment(\.colorScheme, model.panelColor.scheme)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .coordinateSpace(name: "panel")
    }

    private var ink: Color { model.panelColor.flat }

    private var bar: some View {
        let shape = UnevenRoundedRectangle(bottomTrailingRadius: 18, topTrailingRadius: 18)
        return ZStack(alignment: .topLeading) {
            strip.opacity(model.barOpen ? 0 : 1).allowsHitTesting(!model.barOpen)
            details.opacity(model.barOpen ? 1 : 0).allowsHitTesting(model.barOpen)
        }
        .frame(width: model.barOpen ? Self.wide : thin, height: height, alignment: .topLeading)
        .clipShape(shape)
        .background(PanelBackground(color: model.panelColor, leading: 0, trailing: 18))
        .overlay(shape.strokeBorder(Color.primary.opacity(0.10)))
        .animation(Self.flow(model.barOpen), value: model.barOpen)
    }

    /// Compact look: a drop in the middle of the edge; the panel flows out of it.
    private var drop: some View {
        let alert = model.dropAlert
        let out = model.barOpen || model.dropAlertOut || model.shelfCard
        let card = model.shelfShape && !model.barOpen ? ShelfCard.size : nil
        let target = alert?.size ?? card
        let center = target.map { model.cardOffset($0.height, in: height) } ?? model.dropOffset
        let shape = Morph(open: out ? 1 : 0, swell: model.barNear || out ? 1 : 0, target: target,
                          bend: model.barNear && !out ? model.barBend : 0, center: center, brow: model.barBrow)
        return ZStack(alignment: .leading) {
            // Frosted glass under the opened drop; it follows in once the drop has flowed out.
            if model.panelColor.blurs {
                Blur(light: model.panelColor.isLight, leading: 0, trailing: 0,
                     outline: { Morph(open: 1, swell: 1, target: target, center: center, brow: model.barBrow).path(in: $0) },
                     size: CGSize(width: Self.wide, height: height), density: model.panelColor.density)
                    .opacity(out ? 1 : 0)
                    .animation(.easeInOut(duration: 0.3).delay(out ? Self.openTime * 0.55 : 0), value: out)
                    .allowsHitTesting(false)
            }
            // Closed, the drop is never see-through: the slider is for the panel. It has no edge line; a white
            // one casts a soft shadow instead, so as not to be lost against a white window.
            let light = model.panelColor.isLight
            shape.fill(out ? ink : model.panelColor.solid)
                .shadow(color: .black.opacity(!out && light ? 0.4 : 0), radius: 5)
            shape.stroke(Color.primary.opacity(out ? 0.14 : 0))
            details
                .opacity(model.barOpen ? 1 : 0)
                .animation(.easeInOut(duration: 0.3).delay(model.barOpen ? Self.openTime * 0.5 : 0), value: model.barOpen)
                .allowsHitTesting(model.barOpen)
                .clipShape(shape)
            Group {
                // With files waiting on the shelf the drop tells how many.
                if model.showShelf && !model.shelf.isEmpty {
                    Text("\(model.shelf.count)").font(.system(size: 10, weight: .bold)).foregroundStyle(accent)
                        .fixedSize().frame(width: 14)
                } else {
                    Circle().fill(accent).frame(width: model.barNear ? 8 : 6, height: model.barNear ? 8 : 6)
                }
            }
            .offset(x: model.barBrow
                        ? (model.showShelf && !model.shelf.isEmpty ? (model.barNear ? 4.5 : 2) : (model.barNear ? 7.5 : 6))
                        : (model.barNear ? 9 : 2), y: model.dropOffset + (model.barNear && !out ? model.barBend : 0))
            .opacity(out ? 0 : 1)
            if model.shelfShape && !model.barOpen {
                ShelfCard(model: model) { model.shelfCard = false }
                    .offset(y: model.cardOffset(ShelfCard.size.height, in: height))
                    .opacity(model.shelfCard ? 1 : 0)
                    .animation(.easeInOut(duration: 0.18).delay(model.shelfCard ? 0.25 : 0), value: model.shelfCard)
                    .allowsHitTesting(model.shelfCard)
            }
            if let alert {
                // The drop itself has become the notification.
                AlertCard(event: alert.event, width: alert.size.width, accent: accent,
                          countdownDone: alert.countdownDone, bare: true, delay: 0.55, close: closeAlert)
                    .offset(y: model.cardOffset(alert.size.height, in: height))
                    .opacity(model.dropAlertOut ? 1 : 0)
                    .animation(.easeInOut(duration: 0.18).delay(model.dropAlertOut ? 0.32 : 0), value: model.dropAlertOut)
                    .allowsHitTesting(model.dropAlertOut)
            }
        }
        .frame(width: Self.wide, height: height, alignment: .leading)
        .animation(Self.flow(model.barOpen), value: model.barOpen)
        .animation(.easeInOut(duration: 0.55), value: model.dropAlertOut)
        .animation(.easeInOut(duration: 0.42), value: model.shelfCard)
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: model.barNear)
        .animation(.spring(response: 0.3, dampingFraction: 0.55), value: model.barBend)
    }

    /// How many events fit above the program row, the shelf and the batteries.
    private var agendaRows: Int {
        let apps: CGFloat = model.showApps ? CGFloat(AppsRow.rows(model.apps.count)) * (CGFloat(model.appSize) + 4) + 10 : 0
        let fixed: CGFloat = model.showShelf ? (model.shelf.isEmpty ? 320 : 350) : 230
        return max(4, Int((height - fixed - apps) / 52))
    }

    // MARK: thin strip

    private var today: [Event] {
        let start = model.cal.startOfDay(for: model.now)
        let end = model.cal.date(byAdding: .day, value: 1, to: start)!
        return model.events.filter { $0.start < end && $0.end > start }
    }

    private var strip: some View {
        // What is left of the height after the date and the column of squares below.
        let room = height - 110 - CGFloat((model.showBatteries ? model.devices.count : 0) + 1) * 46
        let fit = max(1, Int(room / 46))
        // Too many for the strip: drop the oldest finished ones first.
        let finished = today.filter { !$0.allDay && $0.end <= model.now }.map(\.id)
        let dropped = Set(finished.prefix(max(0, today.count - fit)))
        let shown = Array(today.filter { !dropped.contains($0.id) }.prefix(fit))
        return VStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(fmt(model.now, "EEE").uppercased()).font(.system(size: 9, weight: .semibold)).opacity(PanelColor.faded(0.55))
                Text(fmt(model.now, "d")).font(.system(size: 22, weight: .bold, design: .rounded))
                Text(fmt(model.now, "MMM").uppercased()).font(.system(size: 9, weight: .semibold)).foregroundStyle(accent)
            }
            VStack(spacing: 8) {
                ForEach(shown) { e in item(e) }
            }
            Spacer(minLength: 0)
            if model.showBatteries {
                ForEach(model.devices) { d in
                    square(Double(d.percent) / 100, color: d.percent <= 20 ? .red : accent, icon: d.icon, label: "\(d.percent)%")
                }
            }
            square(model.countdown?.passed(model.now) ?? 0, color: accent, icon: model.countdown == nil ? "plus" : "hourglass",
                   label: model.countdown.map { short($0) } ?? "")
        }
        .padding(.vertical, 12)
        .frame(width: thin)
    }

    /// The calendar's colour as a stripe, with the start time and as much of the name as fits.
    private func item(_ e: Event) -> some View {
        let now = !e.allDay && e.start <= model.now && e.end > model.now
        return HStack(spacing: 4) {
            Capsule().fill(Color(nsColor: e.color)).frame(width: now ? 6 : 4)
            VStack(alignment: .leading, spacing: 1) {
                if !e.allDay {
                    Text(fmt(e.start, "HH:mm")).font(.system(size: 11, weight: .bold)).monospacedDigit()
                        .foregroundStyle(now ? accent : Color.primary)
                }
                Text(e.title).font(.system(size: 9.5)).opacity(0.85)
                    .lineLimit(e.allDay ? 3 : 2).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 5).padding(.trailing, 3)
        .opacity(!e.allDay && e.end <= model.now ? PanelColor.faded(0.4) : 1)
        .help(e.title)
    }

    private func square(_ fraction: Double, color: Color, icon: String, label: String) -> some View {
        VStack(spacing: 1) {
            ZStack {
                SquareGauge(radius: 8).stroke(Color.primary.opacity(0.14), lineWidth: 2.5)
                SquareGauge(radius: 8).trim(from: 0, to: fraction).stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                Image(systemName: icon).font(.system(size: 12))
            }
            .frame(width: 30, height: 30)
            Text(label).font(.system(size: 9)).monospacedDigit().opacity(0.75).lineLimit(1).fixedSize()
        }
        .frame(height: 42)
    }

    private func short(_ c: Countdown) -> String {
        let m = max(0, Int(c.date.timeIntervalSince(model.now) / 60))
        return m >= 1440 ? "\(m / 1440)d" : m >= 60 ? "\(m / 60)h" : "\(m)m"
    }

    // MARK: opened

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                GearSquare(action: openSettings)
                DateTitle(model: model)
                AddSquare(action: addEvent)
            }
            FadeLine()
            // The list gets whatever height is left; the rest is cut off at its bottom.
            Color.clear
                .overlay(alignment: .top) {
                    AgendaView(model: model, maxRows: agendaRows)
                        .onTapGesture(count: 2, perform: openCalendar)
                }
                // In the line of the first heading, right under the "+".
                .overlay(alignment: .topTrailing) { PinButton(model: model).offset(y: -4) }
                .clipped()
            if model.showApps { AppsRow(model: model, add: addApp) }
            FadeLine()
            if model.showShelf { ShelfView(model: model, width: Self.wide - 32) }
            BatteryRow(devices: model.showBatteries ? model.devices : [], scale: model.batteryScale,
                       color: accent, available: Self.wide - 32, countdown: model.countdown, now: model.now,
                       editCountdown: editCountdown, showCountdowns: showCountdowns)
        }
        .padding(16)
        .frame(width: Self.wide, height: height, alignment: .top)
    }
}
