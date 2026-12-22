import AppKit
import IOKit.ps

struct Device: Identifiable {
    let id = UUID()
    let name: String
    let icon: String   // SF Symbol
    let percent: Int
    let charging: Bool
    let order: Int
}

/// Same four colours as the limit gauges in SergeoStat.
enum BatteryColor: String, CaseIterable {
    case mint, green, blue, white

    var title: String {
        switch self {
        case .mint: "Mint"
        case .green: "Green"
        case .blue: "Blue"
        case .white: "White"
        }
    }

    var nsColor: NSColor {
        switch self {
        case .mint: NSColor(srgbRed: 0.43, green: 0.86, blue: 0.75, alpha: 1)
        case .green: NSColor(srgbRed: 0.2, green: 0.78, blue: 0.35, alpha: 1)
        case .blue: NSColor(srgbRed: 0.25, green: 0.61, blue: 1, alpha: 1)
        case .white: NSColor(white: 0.9, alpha: 1)
        }
    }
}

enum Devices {
    private typealias ByType = @convention(c) (Int32) -> Unmanaged<CFTypeRef>?

    /// Mac battery plus Bluetooth accessories (AirPods, case, mouse…).
    static func read() -> [Device] {
        var list: [Device] = []
        if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() {
            list += sources(blob).filter { $0["Type"] as? String == "InternalBattery" }.compactMap(device)
        }
        // Accessories are only listed by this private call (the one `pmset -g accps` uses).
        if let sym = dlsym(dlopen(nil, RTLD_NOW), "IOPSCopyPowerSourcesByType"),
           let blob = unsafeBitCast(sym, to: ByType.self)(4)?.takeRetainedValue() {
            list += sources(blob).filter { $0["Type"] as? String == "Accessory Source" }.compactMap(device)
        }
        return list.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
    }

    private static func sources(_ blob: CFTypeRef) -> [[String: Any]] {
        (IOPSCopyPowerSourcesList(blob).takeRetainedValue() as [CFTypeRef]).compactMap {
            IOPSGetPowerSourceDescription(blob, $0)?.takeUnretainedValue() as? [String: Any]
        }
    }

    private static func device(_ d: [String: Any]) -> Device? {
        guard let cur = d["Current Capacity"] as? Int, let max = d["Max Capacity"] as? Int, max > 0 else { return nil }
        let kind = d["Accessory Category"] as? String ?? ""
        let (icon, order): (String, Int) =
            d["Type"] as? String == "InternalBattery" ? ("laptopcomputer", 0)
            : kind == "Audio Battery Case" ? ("airpods.chargingcase.fill", 2)
            : kind == "Headset" || kind == "Headphone" ? ("airpods.gen3", 1)
            : kind == "Mouse" ? ("computermouse.fill", 3)
            : kind == "Keyboard" ? ("keyboard", 4)
            : kind == "Trackpad" ? ("rectangle.and.hand.point.up.left", 5)
            : ("dot.radiowaves.left.and.right", 6)
        return Device(name: order == 0 ? "Mac" : d["Name"] as? String ?? "", icon: icon, percent: cur * 100 / max,
                      charging: d["Is Charging"] as? Bool ?? false, order: order)
    }
}
