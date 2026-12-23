import SwiftUI
import CoreText

/// The font of the big date at the top. The language is chosen apart from it: see DateLanguage.
enum DateStyle: String, CaseIterable {
    case standard, metalMania, googleSans, roboto, ubuntu

    var title: String {
        switch self {
        case .standard: "Standard"
        case .metalMania: "Metal Mania"
        case .googleSans: "Google Sans"
        case .roboto: "Roboto"
        case .ubuntu: "Ubuntu"
        }
    }

    private var fontName: String? {
        switch self {
        case .standard: nil
        case .metalMania: "MetalMania-Regular"
        case .googleSans: "GoogleSans-Bold"
        case .roboto: "Roboto-Bold"
        case .ubuntu: "Ubuntu-Bold"
        }
    }

    /// The chosen font is used for every language. Letters it does not have are drawn by macOS in another.
    /// Only *Standard* takes the language's own macOS font.
    func font(size: CGFloat, language: DateLanguage) -> Font {
        (fontName ?? language.ownFont).map { .custom($0, fixedSize: size) } ?? .system(size: size, weight: .semibold)
    }

    /// Makes the bundled Google fonts usable by name.
    static func registerFonts() {
        for url in Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? [] {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

enum DateLanguage: String, CaseIterable {
    case english, russian, latvian, german, french, spanish, arabic, hebrew, chinese, japanese, korean, hindi, thai

    var title: String {
        switch self {
        case .english: "English"
        case .russian: "Русский"
        case .latvian: "Latviešu"
        case .german: "Deutsch"
        case .french: "Français"
        case .spanish: "Español"
        case .arabic: "العربية"
        case .hebrew: "עברית"
        case .chinese: "中文"
        case .japanese: "日本語"
        case .korean: "한국어"
        case .hindi: "हिन्दी"
        case .thai: "ไทย"
        }
    }

    var ownFont: String? {
        switch self {
        case .english, .russian, .latvian, .german, .french, .spanish: nil
        case .arabic: "GeezaPro-Bold"
        case .hebrew: "ArialHebrew-Bold"
        case .chinese: "PingFangSC-Semibold"
        case .japanese: "HiraginoSans-W6"
        case .korean: "AppleSDGothicNeo-Bold"
        case .hindi: "KohinoorDevanagari-Semibold"
        case .thai: "Thonburi-Bold"
        }
    }

    private var locale: String {
        switch self {
        case .english: "en_GB"
        case .russian: "ru_RU"
        case .latvian: "lv_LV"
        case .german: "de_DE"
        case .french: "fr_FR"
        case .spanish: "es_ES"
        case .arabic: "ar_EG"
        case .hebrew: "he_IL"
        case .chinese: "zh_CN"
        case .japanese: "ja_JP"
        case .korean: "ko_KR"
        case .hindi: "hi_IN"
        case .thai: "th_TH"
        }
    }

    func text(_ date: Date) -> String {
        let f = DateFormatter()
        // Gregorian everywhere: some locales would otherwise count years differently.
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: locale)
        if self == .english { f.dateFormat = "d MMMM yyyy" }
        else { f.setLocalizedDateFormatFromTemplate("dMMMMyyyy") }
        return f.string(from: date)
    }

    /// The same date for two lines: the day with its month above the year.
    func lines(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: locale)
        f.setLocalizedDateFormatFromTemplate("dMMMM")
        let day = f.string(from: date)
        f.setLocalizedDateFormatFromTemplate("y")
        return day + "\n" + f.string(from: date)
    }
}

/// The date at its chosen size: on one line where it fits, otherwise on two, so that a long one (Latvian)
/// is not shrunk until the larger sizes look alike. Only what is still too wide shrinks.
struct DateTitle: View {
    @ObservedObject var model: Model

    var body: some View {
        let language = model.dateLanguage
        let font = model.dateStyle.font(size: 18 * model.dateScale, language: language)
        ViewThatFits(in: .horizontal) {
            Text(language.text(model.now)).font(font).fixedSize()
            Text(language.lines(model.now)).font(font).multilineTextAlignment(.center).fixedSize()
            Text(language.lines(model.now)).font(font).multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.4)
        }
        .frame(maxWidth: .infinity)
    }
}
