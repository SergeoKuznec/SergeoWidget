import SwiftUI
import CoreText

/// The big date at the top: a Google font (English) or another language in a macOS font.
enum DateStyle: String, CaseIterable {
    case standard, metalMania, googleSans, roboto, ubuntu
    case arabic, hebrew, chinese, japanese, korean, hindi, thai, russian, latvian

    static let fonts: [DateStyle] = [.standard, .metalMania, .googleSans, .roboto, .ubuntu]
    static let languages: [DateStyle] = [.arabic, .hebrew, .chinese, .japanese, .korean, .hindi, .thai, .russian, .latvian]

    var title: String {
        switch self {
        case .standard: "Standard"
        case .metalMania: "Metal Mania"
        case .googleSans: "Google Sans"
        case .roboto: "Roboto"
        case .ubuntu: "Ubuntu"
        case .arabic: "العربية"
        case .hebrew: "עברית"
        case .chinese: "中文"
        case .japanese: "日本語"
        case .korean: "한국어"
        case .hindi: "हिन्दी"
        case .thai: "ไทย"
        case .russian: "Русский"
        case .latvian: "Latviešu"
        }
    }

    private var fontName: String? {
        switch self {
        case .standard, .russian, .latvian: nil
        case .metalMania: "MetalMania-Regular"
        case .googleSans: "GoogleSans-Bold"
        case .roboto: "Roboto-Bold"
        case .ubuntu: "Ubuntu-Bold"
        case .arabic: "GeezaPro-Bold"
        case .hebrew: "ArialHebrew-Bold"
        case .chinese: "PingFangSC-Semibold"
        case .japanese: "HiraginoSans-W6"
        case .korean: "AppleSDGothicNeo-Bold"
        case .hindi: "KohinoorDevanagari-Semibold"
        case .thai: "Thonburi-Bold"
        }
    }

    private var locale: String? {
        switch self {
        case .arabic: "ar_EG"
        case .hebrew: "he_IL"
        case .chinese: "zh_CN"
        case .japanese: "ja_JP"
        case .korean: "ko_KR"
        case .hindi: "hi_IN"
        case .thai: "th_TH"
        case .russian: "ru_RU"
        case .latvian: "lv_LV"
        default: nil
        }
    }

    func font(size: CGFloat) -> Font {
        fontName.map { .custom($0, fixedSize: size) } ?? .system(size: size, weight: .semibold)
    }

    func text(_ date: Date) -> String {
        let f = DateFormatter()
        // Gregorian everywhere: some locales would otherwise count years differently.
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: locale ?? "en_GB")
        if locale == nil { f.dateFormat = "d MMMM yyyy" }
        else { f.setLocalizedDateFormatFromTemplate("dMMMMyyyy") }
        return f.string(from: date)
    }

    /// Makes the bundled Google fonts usable by name.
    static func registerFonts() {
        for url in Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? [] {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}
