import Foundation
import SwiftUI
import CFNetwork

// MARK: - Catalog

enum CurrencyCatalog {
    static let names: [String: String] = [
        "CNY": "人民币", "USD": "美元", "EUR": "欧元", "JPY": "日元", "HKD": "港币",
        "GBP": "英镑", "NZD": "新西兰元", "AUD": "澳元", "CAD": "加元", "SGD": "新加坡元",
        "CHF": "瑞士法郎", "KRW": "韩元", "THB": "泰铢", "MYR": "马来西亚林吉特", "TWD": "新台币",
        "INR": "印度卢比", "RUB": "俄罗斯卢布", "AED": "阿联酋迪拉姆", "SAR": "沙特里亚尔",
        "QAR": "卡塔尔里亚尔", "KWD": "科威特第纳尔", "BHD": "巴林第纳尔", "OMR": "阿曼里亚尔",
        "ILS": "以色列新谢克尔", "ZAR": "南非兰特", "EGP": "埃及镑", "TRY": "土耳其里拉",
        "SEK": "瑞典克朗", "NOK": "挪威克朗", "DKK": "丹麦克朗", "PLN": "波兰兹罗提",
        "CZK": "捷克克朗", "HUF": "匈牙利福林", "RON": "罗马尼亚列伊", "BGN": "保加利亚列弗",
        "ISK": "冰岛克朗", "UAH": "乌克兰格里夫纳", "PHP": "菲律宾比索", "IDR": "印尼盾",
        "VND": "越南盾", "MMK": "缅元", "KHR": "柬埔寨瑞尔", "LAK": "老挝基普",
        "MNT": "蒙古图格里克", "KZT": "哈萨克斯坦坚戈", "PKR": "巴基斯坦卢比", "BDT": "孟加拉塔卡",
        "LKR": "斯里兰卡卢比", "BRL": "巴西雷亚尔", "MXN": "墨西哥比索", "CLP": "智利比索",
        "COP": "哥伦比亚比索", "PEN": "秘鲁索尔", "ARS": "阿根廷比索", "FJD": "斐济元",
        "PGK": "巴布亚新几内亚基那", "WST": "萨摩亚塔拉", "TOP": "汤加潘加", "XPF": "太平洋法郎",
        "BND": "文莱元", "MOP": "澳门元", "BWP": "博茨瓦纳普拉", "NGN": "尼日利亚奈拉",
        "KES": "肯尼亚先令", "GHS": "加纳塞地", "MAD": "摩洛哥迪拉姆", "TND": "突尼斯第纳尔",
        "JOD": "约旦第纳尔", "LBP": "黎巴嫩镑", "IQD": "伊拉克第纳尔", "IRR": "伊朗里亚尔",
        "AFN": "阿富汗尼", "NPR": "尼泊尔卢比", "MVR": "马尔代夫拉菲亚", "SCR": "塞舌尔卢比",
        "MUR": "毛里求斯卢比", "ETB": "埃塞俄比亚比尔", "TZS": "坦桑尼亚先令", "UGX": "乌干达先令",
        "XOF": "西非法郎", "XAF": "中非法郎", "BAM": "波黑可兑换马克", "MKD": "马其顿第纳尔",
        "RSD": "塞尔维亚第纳尔", "ALL": "阿尔巴尼亚列克", "MDL": "摩尔多瓦列伊", "GEL": "格鲁吉亚拉里",
        "AMD": "亚美尼亚德拉姆", "AZN": "阿塞拜疆马纳特", "UZS": "乌兹别克斯坦苏姆", "KGS": "吉尔吉斯斯坦索姆",
        "TJS": "塔吉克斯坦索莫尼", "TMT": "土库曼斯坦马纳特", "BYN": "白俄罗斯卢布", "BOB": "玻利维亚诺",
        "PYG": "巴拉圭瓜拉尼", "UYU": "乌拉圭比索", "GYD": "圭亚那元", "SRD": "苏里南元",
        "BBD": "巴巴多斯元", "BZD": "伯利兹元", "JMD": "牙买加元", "TTD": "特立尼达和多巴哥元",
        "BSD": "巴哈马元", "BMD": "百慕大元", "KYD": "开曼群岛元", "AWG": "阿鲁巴弗罗林",
        "ANG": "荷属安的列斯盾", "XCD": "东加勒比元", "DOP": "多米尼加比索", "HTG": "海地古德",
        "CUP": "古巴比索", "NIO": "尼加拉瓜科多巴", "CRC": "哥斯达黎加科朗", "PAB": "巴拿马巴波亚",
        "GTQ": "危地马拉格查尔", "HNL": "洪都拉斯伦皮拉", "SVC": "萨尔瓦多科朗"
    ]

    static let popular = ["CNY", "USD", "NZD", "EUR", "JPY", "HKD", "GBP", "AUD", "CAD", "SGD", "KRW", "THB", "CHF", "MYR", "TWD"]

    static let tableDefaults = ["CNY", "USD", "EUR", "JPY", "HKD", "GBP", "NZD", "AUD", "CAD", "SGD", "KRW", "THB", "CHF", "MYR", "INR"]

    static let symbols: [String: String] = [
        "CNY": "¥", "USD": "$", "NZD": "NZ$", "AUD": "A$", "CAD": "C$", "HKD": "HK$",
        "SGD": "S$", "EUR": "€", "JPY": "¥", "GBP": "£", "KRW": "₩", "THB": "฿",
        "INR": "₹", "RUB": "₽", "TWD": "NT$", "CHF": "CHF", "MYR": "RM", "VND": "₫",
        "PHP": "₱", "IDR": "Rp", "AED": "د.إ", "SAR": "﷼"
    ]

    static func name(_ code: String) -> String { L(names[code] ?? code) }

    static func symbol(_ code: String) -> String { symbols[code] ?? "" }

    static let flagCountries: [String: String] = [
        "USD": "US", "CNY": "CN", "EUR": "EU", "JPY": "JP", "HKD": "HK", "GBP": "GB",
        "NZD": "NZ", "AUD": "AU", "CAD": "CA", "SGD": "SG", "CHF": "CH", "KRW": "KR",
        "THB": "TH", "MYR": "MY", "TWD": "TW", "INR": "IN", "RUB": "RU", "AED": "AE",
        "SAR": "SA", "QAR": "QA", "KWD": "KW", "BHD": "BH", "OMR": "OM", "ILS": "IL",
        "ZAR": "ZA", "EGP": "EG", "TRY": "TR", "SEK": "SE", "NOK": "NO", "DKK": "DK",
        "PLN": "PL", "CZK": "CZ", "HUF": "HU", "RON": "RO", "BGN": "BG", "ISK": "IS",
        "UAH": "UA", "PHP": "PH", "IDR": "ID", "VND": "VN", "MMK": "MM", "KHR": "KH",
        "LAK": "LA", "MNT": "MN", "KZT": "KZ", "PKR": "PK", "BDT": "BD", "LKR": "LK",
        "BRL": "BR", "MXN": "MX", "CLP": "CL", "COP": "CO", "PEN": "PE", "ARS": "AR",
        "FJD": "FJ", "PGK": "PG", "WST": "WS", "TOP": "TO", "XPF": "PF", "BND": "BN",
        "MOP": "MO", "BWP": "BW", "NGN": "NG", "KES": "KE", "GHS": "GH", "MAD": "MA",
        "TND": "TN", "JOD": "JO", "LBP": "LB", "IQD": "IQ", "IRR": "IR", "AFN": "AF",
        "NPR": "NP", "MVR": "MV", "SCR": "SC", "MUR": "MU", "ETB": "ET", "TZS": "TZ",
        "UGX": "UG", "BAM": "BA", "MKD": "MK", "RSD": "RS", "ALL": "AL", "MDL": "MD",
        "GEL": "GE", "AMD": "AM", "AZN": "AZ", "UZS": "UZ", "KGS": "KG", "TJS": "TJ",
        "TMT": "TM", "BYN": "BY", "BOB": "BO", "PYG": "PY", "UYU": "UY", "GYD": "GY",
        "SRD": "SR", "BBD": "BB", "BZD": "BZ", "JMD": "JM", "TTD": "TT", "BSD": "BS",
        "BMD": "BM", "KYD": "KY", "AWG": "AW", "ANG": "CW", "DOP": "DO", "HTG": "HT",
        "CUP": "CU", "NIO": "NI", "CRC": "CR", "PAB": "PA", "GTQ": "GT", "HNL": "HN",
        "SVC": "SV"
    ]

    static func flag(_ code: String) -> String {
        let upper = code.uppercased()
        let country = flagCountries[upper] ?? upper
        guard country.count == 2 else { return "◆" }
        var s = ""
        for ch in country.unicodeScalars {
            guard let scalar = UnicodeScalar(0x1F1E6 + ch.value - 65) else { return "◆" }
            s.unicodeScalars.append(scalar)
        }
        return s
    }

    static func label(_ code: String) -> String {
        "\(flag(code)) \(code) \(name(code))"
    }
}

// MARK: - API model / fetch

struct CurrencyRates: Codable, Equatable {
    var base: String
    var rates: [String: Double]
    var updatedAt: Date
    var nextUpdateAt: Date?
}

enum CurrencyAPIError: LocalizedError {
    case badResponse(Int)
    case invalidData(String)

    var errorDescription: String? {
        switch self {
        case .badResponse(let code): return "汇率接口返回 HTTP \(code)"
        case .invalidData(let msg): return msg
        }
    }
}

enum CurrencyAPI {
    static let endpoint = "https://open.er-api.com/v6/latest/USD"

    static func parse(_ data: Data) throws -> CurrencyRates {
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CurrencyAPIError.invalidData("汇率数据格式无法解析")
        }
        let result = (obj["result"] as? String) ?? ""
        guard result == "success" else {
            let type = (obj["error-type"] as? String) ?? "unknown"
            throw CurrencyAPIError.invalidData("汇率接口返回错误：\(type)")
        }
        guard let base = obj["base_code"] as? String,
              let raw = obj["rates"] as? [String: Any] else {
            throw CurrencyAPIError.invalidData("汇率数据缺少 base/rates")
        }
        var rates: [String: Double] = [:]
        for (k, v) in raw {
            if let d = v as? Double { rates[k.uppercased()] = d }
            else if let n = v as? NSNumber { rates[k.uppercased()] = n.doubleValue }
        }
        guard !rates.isEmpty else {
            throw CurrencyAPIError.invalidData("汇率数据为空")
        }
        let updated: Date
        if let ts = (obj["time_last_update_unix"] as? NSNumber)?.doubleValue {
            updated = Date(timeIntervalSince1970: ts)
        } else {
            updated = Date()
        }
        let next: Date?
        if let ts = (obj["time_next_update_unix"] as? NSNumber)?.doubleValue {
            next = Date(timeIntervalSince1970: ts)
        } else {
            next = nil
        }
        return CurrencyRates(base: base, rates: rates, updatedAt: updated, nextUpdateAt: next)
    }

    static func fetch(proxy: String?) async throws -> CurrencyRates {
        guard let url = URL(string: endpoint) else {
            throw CurrencyAPIError.invalidData("接口地址无效")
        }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 25
        if let p = proxy, let pu = URL(string: p), let host = pu.host, let port = pu.port {
            config.connectionProxyDictionary = [
                kCFNetworkProxiesHTTPEnable as String: 1,
                kCFNetworkProxiesHTTPProxy as String: host,
                kCFNetworkProxiesHTTPPort as String: port,
                kCFNetworkProxiesHTTPSEnable as String: 1,
                kCFNetworkProxiesHTTPSProxy as String: host,
                kCFNetworkProxiesHTTPSPort as String: port
            ]
        } else {
            config.connectionProxyDictionary = [:]
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await URLSession(configuration: config).data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            throw CurrencyAPIError.badResponse(code)
        }
        return try parse(data)
    }
}

// MARK: - Store

@MainActor
final class CurrencyStore: ObservableObject {
    @Published var amountText: String = "100"
    @Published var fromCode: String = "USD"
    @Published var toCode: String = "CNY"
    @Published var rates: [String: Double] = [:]      // per 1 USD
    @Published var updatedAt: Date?
    @Published var nextUpdateAt: Date?
    @Published var isRefreshing = false
    @Published var errorMessage: String?
    @Published var decimals: Int = 2
    @Published var autoRefresh: Bool = true
    @Published var lastRefreshAttempt: Date?

    static let cacheKey = "shoubian.currency.cache.v1"

    init() {
        loadCache()
    }

    var availableCodes: [String] {
        if rates.isEmpty { return CurrencyCatalog.popular }
        return rates.keys.sorted()
    }

    var amount: Double? {
        let cleaned = amountText.replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "，", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let v = Double(cleaned), v.isFinite else { return nil }
        return v
    }

    var convertedValue: Double? {
        guard let amount, let f = rates[fromCode], let t = rates[toCode], f > 0 else { return nil }
        return amount * t / f
    }

    var unitRate: Double? {
        guard let f = rates[fromCode], let t = rates[toCode], f > 0 else { return nil }
        return t / f
    }

    var inverseRate: Double? {
        guard let r = unitRate, r > 0 else { return nil }
        return 1 / r
    }

    var isStale: Bool {
        guard let updatedAt else { return true }
        if let next = nextUpdateAt {
            return Date() > next.addingTimeInterval(3600)
        }
        return Date().timeIntervalSince(updatedAt) > 6 * 3600
    }

    private static func systemProxy() -> String? {
        guard let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any] else { return nil }
        let enabled = (settings[kCFNetworkProxiesHTTPEnable as String] as? NSNumber)?.boolValue ?? false
        let host = settings[kCFNetworkProxiesHTTPProxy as String] as? String ?? ""
        let port = (settings[kCFNetworkProxiesHTTPPort as String] as? NSNumber)?.intValue ?? 0
        if enabled, !host.isEmpty, port > 0 { return "http://\(host):\(port)" }
        return nil
    }

    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        errorMessage = nil
        lastRefreshAttempt = Date()
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let r = try await CurrencyAPI.fetch(proxy: nil)
                self.apply(r)
            } catch {
                let proxy = CurrencyStore.systemProxy()
                var secondError: Error = error
                if let proxy {
                    do {
                        let r = try await CurrencyAPI.fetch(proxy: proxy)
                        self.apply(r)
                        self.isRefreshing = false
                        return
                    } catch {
                        secondError = error
                    }
                }
                self.errorMessage = LF("获取实时汇率失败：%@", secondError.localizedDescription)
            }
            self.isRefreshing = false
        }
    }

    private func apply(_ r: CurrencyRates) {
        rates = r.rates
        updatedAt = r.updatedAt
        nextUpdateAt = r.nextUpdateAt
        if rates[fromCode] == nil { fromCode = "USD" }
        if rates[toCode] == nil { toCode = "CNY" }
        if rates[fromCode] == nil { fromCode = rates.keys.sorted().first ?? "USD" }
        saveCache()
    }

    func swapCurrencies() {
        let oldFrom = fromCode
        fromCode = toCode
        toCode = oldFrom
    }

    func setTarget(_ code: String) {
        guard code != fromCode else { return }
        toCode = code
    }

    // MARK: Formatting

    func formatted(_ value: Double, digits: Int? = nil) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "zh_CN")
        f.usesGroupingSeparator = true
        f.minimumFractionDigits = digits ?? decimals
        f.maximumFractionDigits = digits ?? decimals
        return f.string(from: NSNumber(value: value)) ?? String(format: "%.\(digits ?? decimals)f", value)
    }

    func formatRate(_ value: Double) -> String {
        let digits: Int
        if value >= 100 { digits = 2 }
        else if value >= 1 { digits = 4 }
        else if value >= 0.01 { digits = 5 }
        else { digits = 6 }
        return formatted(value, digits: digits)
    }

    var resultText: String {
        guard let v = convertedValue else { return "—" }
        let sym = CurrencyCatalog.symbol(toCode)
        let num = formatted(v)
        return sym.isEmpty ? "\(num) \(toCode)" : "\(sym) \(num)"
    }

    var rateLine: String {
        guard let r = unitRate else { return "—" }
        return "1 \(fromCode) = \(formatRate(r)) \(toCode)"
    }

    var inverseRateLine: String {
        guard let r = inverseRate else { return "—" }
        return "1 \(toCode) = \(formatRate(r)) \(fromCode)"
    }

    var updatedText: String {
        guard let updatedAt else { return L("尚未更新") }
        let f = DateFormatter()
        if isEnglishUI {
            f.locale = Locale(identifier: "en_US")
            f.dateFormat = "MMM d, HH:mm"
        } else {
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = "M月d日 HH:mm"
        }
        return f.string(from: updatedAt)
    }

    var tableTargets: [String] {
        var list = CurrencyCatalog.tableDefaults.filter { $0 != fromCode && rates[$0] != nil }
        for code in rates.keys.sorted() where list.count < 12 && code != fromCode && !list.contains(code) {
            if CurrencyCatalog.names[code] != nil { list.append(code) }
        }
        return list
    }

    func tableRate(_ code: String) -> Double? {
        guard let f = rates[fromCode], let t = rates[code], f > 0 else { return nil }
        return t / f
    }

    // MARK: Cache

    private func saveCache() {
        let cached = CurrencyRates(base: "USD", rates: rates, updatedAt: updatedAt ?? Date(), nextUpdateAt: nextUpdateAt)
        if let data = try? JSONEncoder().encode(cached) {
            UserDefaults.standard.set(data, forKey: CurrencyStore.cacheKey)
        }
    }

    private func loadCache() {
        guard let data = UserDefaults.standard.data(forKey: CurrencyStore.cacheKey),
              let cached = try? JSONDecoder().decode(CurrencyRates.self, from: data),
              !cached.rates.isEmpty else { return }
        rates = cached.rates
        updatedAt = cached.updatedAt
        nextUpdateAt = cached.nextUpdateAt
    }

    /// Local fixture for previews / screenshots without network (`--currency-demo`).
    func loadDemo() {
        let sample: [String: Double] = [
            "USD": 1, "CNY": 6.71033, "NZD": 1.867264, "EUR": 0.935268, "JPY": 161.702652,
            "HKD": 7.835059, "GBP": 0.782579, "AUD": 1.547724, "CAD": 1.4021, "SGD": 1.30217,
            "KRW": 1343.957739, "THB": 34.219354, "CHF": 0.8842, "MYR": 4.4721, "TWD": 31.52,
            "INR": 84.12, "RUB": 92.4, "AED": 3.6725, "ZAR": 18.32, "SEK": 10.62
        ]
        rates = sample
        updatedAt = Date()
        nextUpdateAt = Date().addingTimeInterval(12 * 3600)
        amountText = "100"
        fromCode = "USD"
        toCode = "CNY"
        errorMessage = nil
    }
}
