import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case zhHans = "zh-Hans"
    case en = "en"

    var id: String { rawValue }

    /// 设置界面显示名（"English" 两种语言下都不变）
    var title: String {
        switch self {
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }
}

enum Localization {
    static let defaultsKey = "shoubian.language"

    /// 首次启动跟随系统语言；之后用设置里选的语言。
    static var current: AppLanguage {
        if let raw = UserDefaults.standard.string(forKey: defaultsKey),
           let lang = AppLanguage(rawValue: raw) {
            return lang
        }
        let pref = Locale.preferredLanguages.first ?? "en"
        return pref.hasPrefix("zh") ? .zhHans : .en
    }

    /// 写入语言偏好：AppleLanguages 决定下次启动时 Bundle 读取哪个 lproj。
    static func save(_ lang: AppLanguage) {
        UserDefaults.standard.set(lang.rawValue, forKey: defaultsKey)
        UserDefaults.standard.set([lang.rawValue], forKey: "AppleLanguages")
        UserDefaults.standard.synchronize()
    }

    static func apply(_ lang: AppLanguage) {
        UserDefaults.standard.set([lang.rawValue], forKey: "AppleLanguages")
        UserDefaults.standard.synchronize()
    }
}

/// 当前界面是否英文（用于日期/数量格式等）
var isEnglishUI: Bool {
    (Bundle.main.preferredLocalizations.first ?? "zh").hasPrefix("en")
}

/// 动态字符串（拼出来的状态、错误、提示）也要走 Localizable：用 L("中文") 或 Text(LocalizedStringKey(str))。
func L(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: key, table: nil)
}

/// 带参数的本地化（参数统一转字符串，格式串里用 %@）。
func LF(_ format: String, _ args: String...) -> String {
    var s = L(format)
    for a in args {
        if let r = s.range(of: "%@") {
            s.replaceSubrange(r, with: a)
        } else {
            break
        }
    }
    return s
}
