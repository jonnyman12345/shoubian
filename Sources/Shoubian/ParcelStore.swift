import SwiftUI
import AppKit
import Foundation

// MARK: - Models

struct ParcelCarrier: Identifiable, Hashable {
    let id: String
    let name: String
    static let auto = ParcelCarrier(id: "auto", name: "自动识别")

    static let all: [ParcelCarrier] = [
        .auto,
        ParcelCarrier(id: "shunfeng", name: "顺丰速运"),
        ParcelCarrier(id: "zhongtong", name: "中通快递"),
        ParcelCarrier(id: "yuantong", name: "圆通速递"),
        ParcelCarrier(id: "shentong", name: "申通快递"),
        ParcelCarrier(id: "yunda", name: "韵达快递"),
        ParcelCarrier(id: "ems", name: "EMS"),
        ParcelCarrier(id: "youzhengguonei", name: "中国邮政"),
        ParcelCarrier(id: "jd", name: "京东物流"),
        ParcelCarrier(id: "jtexpress", name: "极兔速递"),
        ParcelCarrier(id: "debangkuaidi", name: "德邦快递"),
        ParcelCarrier(id: "huitongkuaidi", name: "百世快递"),
        ParcelCarrier(id: "tiantian", name: "天天快递"),
        ParcelCarrier(id: "zhaijisong", name: "宅急送"),
        ParcelCarrier(id: "dhl", name: "DHL"),
        ParcelCarrier(id: "ups", name: "UPS"),
        ParcelCarrier(id: "fedex", name: "FedEx"),
        ParcelCarrier(id: "usps", name: "USPS"),
        ParcelCarrier(id: "tnt", name: "TNT"),
        ParcelCarrier(id: "auspost", name: "澳大利亚邮政"),
        ParcelCarrier(id: "youzhengguoji", name: "国际邮政")
    ]

    static func name(for code: String) -> String {
        all.first { $0.id == code }?.name ?? code
    }
}

struct ParcelEvent: Codable, Identifiable, Hashable {
    var id = UUID()
    let time: String
    let context: String
    let location: String
}

struct ParcelResult: Codable, Equatable {
    let number: String
    let carrierCode: String
    let carrierName: String
    let state: String
    let isChecked: Bool
    let events: [ParcelEvent]
    let fetchedAt: Date

    var statusText: String {
        if isChecked || state == "3" { return "已签收" }
        switch state {
        case "1": return "已揽收"
        case "0": return "运输中"
        case "2": return "疑难件"
        case "4": return "退签"
        case "5": return "派件中"
        case "6": return "退回"
        case "7": return "转投"
        case "14": return "拒签"
        default: return "运输中"
        }
    }

    var statusColor: Color {
        if isChecked || state == "3" { return Color(hex: 0x1E9E62) }
        switch state {
        case "5", "2", "7": return Color(hex: 0xD9830B)
        case "4", "6", "14": return Color(hex: 0xD70015)
        default: return Color(hex: 0x0B6FE0)
        }
    }
}

struct ParcelHistoryItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var number: String
    var carrierCode: String
    var carrierName: String
    var remark: String
    var status: String
    var date: Date
}

enum ParcelError: LocalizedError {
    case emptyNumber
    case unknownCarrier
    case notFound
    case badNumber
    case tooFrequent
    case badResponse
    case network
    case timeout
    case service(String)

    var errorDescription: String? {
        switch self {
        case .emptyNumber: return L("请输入快递单号")
        case .unknownCarrier: return L("未能识别快递公司，请在右侧手动选择快递公司后重试")
        case .notFound: return L("查询无结果：请检查单号是否正确；刚寄出的单号请稍后再试；顺丰 / 圆通等隐私面单需要填写手机号后四位（右侧选填）。")
        case .badNumber: return L("单号格式有误，请检查后重试")
        case .tooFrequent: return L("查询太频繁了，请稍后再试")
        case .badResponse: return L("返回数据无法解析，请稍后重试")
        case .network: return L("网络连接失败，请检查网络后重试")
        case .timeout: return L("查询超时，请稍后重试")
        case .service(let m): return L(m)
        }
    }
}

// MARK: - API (快递100 公共查询接口，免 Key)

enum ParcelAPI {
    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36"

    /// 复用同一个 URLSession 才能保存快递100 下发的 WWWID / csrftoken 等 Cookie。
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 25
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.httpCookieStorage = .shared
        // 快递100 会拦截部分代理出口 IP（返回 301 非法请求），这里固定直连
        config.connectionProxyDictionary = [
            kCFNetworkProxiesHTTPEnable as String: 0,
            kCFNetworkProxiesHTTPSEnable as String: 0,
            kCFNetworkProxiesSOCKSEnable as String: 0
        ]
        return URLSession(configuration: config)
    }()

    private static var warmedUp = false

    /// 先访问一下首页，拿 WWWID / csrftoken；没有 Cookie 时接口经常返回 301 非法请求。
    private static func warmUp(force: Bool = false) async {
        if warmedUp && !force { return }
        warmedUp = true
        guard let url = URL(string: "https://www.kuaidi100.com/") else { return }
        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 10
        _ = try? await session.data(for: req)
    }

    private static func makeRequest(_ url: URL) -> URLRequest {
        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("zh-CN,zh;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        req.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        req.setValue("https://www.kuaidi100.com/", forHTTPHeaderField: "Referer")
        return req
    }

    /// 自动识别失败时，按常见单号前缀/规则猜一个快递公司再试一次。
    static func guessCarrier(number: String) -> (code: String, name: String)? {
        let n = number.uppercased()
        if n.hasPrefix("SF") { return ("shunfeng", "顺丰速运") }
        if n.hasPrefix("YT") { return ("yuantong", "圆通速递") }
        if n.hasPrefix("JT") { return ("jtexpress", "极兔速递") }
        if n.hasPrefix("YD") { return ("yunda", "韵达快递") }
        if n.hasPrefix("JD") { return ("jd", "京东物流") }
        if n.hasPrefix("ZTO") { return ("zhongtong", "中通快递") }
        if n.hasPrefix("STO") { return ("shentong", "申通快递") }
        if n.hasPrefix("EMS") { return ("ems", "EMS") }
        if n.hasPrefix("DPK") || n.hasPrefix("DBL") { return ("debangkuaidi", "德邦快递") }
        if n.allSatisfy({ $0.isNumber }) {
            if n.hasPrefix("77") && n.count == 13 { return ("shentong", "申通快递") }
            if (n.hasPrefix("73") || n.hasPrefix("75") || n.hasPrefix("78")) && n.count == 14 { return ("zhongtong", "中通快递") }
        }
        return nil
    }

    static func fetchAuto(number: String) async -> (code: String, name: String)? {
        await warmUp()
        var comps = URLComponents(string: "https://www.kuaidi100.com/autonumber/autoComNum")
        comps?.queryItems = [
            URLQueryItem(name: "resultv2", value: "1"),
            URLQueryItem(name: "text", value: number)
        ]
        guard let url = comps?.url else { return nil }
        struct Response: Decodable {
            let auto: [Company]?
            let returnCode: String?
        }
        struct Company: Decodable { let comCode: String?; let name: String? }
        for attempt in 0..<2 {
            var req = makeRequest(url)
            req.timeoutInterval = 12
            if let (data, _) = try? await session.data(for: req),
               let r = try? JSONDecoder().decode(Response.self, from: data) {
                if let c = r.auto?.first, let code = c.comCode, !code.isEmpty {
                    return (code, c.name?.isEmpty == false ? c.name! : ParcelCarrier.name(for: code))
                }
                if attempt == 0 {
                    // 301 非法请求 / 被限流：重新拿 Cookie 再试
                    await warmUp(force: true)
                    continue
                }
            } else if attempt == 0 {
                await warmUp(force: true)
                continue
            }
        }
        return nil
    }

    /// 极数本源免费版快递查询（备用源，支持 韵达/圆通/申通/顺丰/中通/极兔；顺丰/中通/极兔需手机尾号）
    private static let apizeroCodes: [String: String] = [
        "yunda": "yunda",
        "yuantong": "yto",
        "shentong": "sto",
        "shunfeng": "sf",
        "zhongtong": "zto",
        "jtexpress": "jt"
    ]

    static func fetchApizero(number: String, carrierCode: String, carrierName: String, phone: String) async throws -> ParcelResult {
        guard let com = apizeroCodes[carrierCode] else {
            throw ParcelError.service(L("备用查询源不支持这家快递"))
        }
        var comps = URLComponents(string: "https://v1.apizero.cn/api/express")
        var items = [
            URLQueryItem(name: "number", value: number),
            URLQueryItem(name: "com", value: com)
        ]
        let digits = phone.filter { $0.isNumber }
        if !digits.isEmpty { items.append(URLQueryItem(name: "phone", value: digits)) }
        comps?.queryItems = items
        guard let url = comps?.url else { throw ParcelError.badResponse }
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch let e as URLError {
            if e.code == .timedOut { throw ParcelError.timeout }
            throw ParcelError.network
        } catch {
            throw ParcelError.network
        }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw ParcelError.network }
        struct AzResponse: Decodable {
            let code: Int?
            let msg: String?
            let data: AzData?
        }
        struct AzData: Decodable {
            let number: String?
            let com: String?
            let com_name: String?
            let state: Int?
            let status: String?
            let status_desc: String?
            let traces: [AzTrace]?
        }
        struct AzTrace: Decodable {
            let time: String?
            let content: String?
            let location: String?
        }
        guard let r = try? JSONDecoder().decode(AzResponse.self, from: data) else {
            if ProcessInfo.processInfo.environment["SHOUBIAN_DEBUG_PARCEL"] == "1" {
                FileHandle.standardError.write("PARCEL apizero decode fail body=\(String(data: data.prefix(200), encoding: .utf8) ?? "")\n".data(using: .utf8)!)
            }
            throw ParcelError.badResponse
        }
        guard r.code == 0, let d = r.data else {
            if let m = r.msg, !m.isEmpty { throw ParcelError.service(m) }
            throw ParcelError.notFound
        }
        let traces = (d.traces ?? []).compactMap { t -> ParcelEvent? in
            let content = (t.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if content.isEmpty { return nil }
            return ParcelEvent(time: t.time ?? "", context: content, location: t.location ?? "")
        }.sorted { $0.time > $1.time }
        guard !traces.isEmpty else { throw ParcelError.notFound }
        // 状态映射
        let st = (d.status ?? "").uppercased()
        let desc = d.status_desc ?? ""
        var state = "0"
        var checked = false
        if st.contains("SIGN") || st.contains("DELIVER") || desc.contains("签收") {
            state = "3"; checked = true
        } else if st.contains("COLLECT") || st.contains("PICK") || desc.contains("揽收") || desc.contains("揽件") {
            state = "1"
        } else if st.contains("DISPATCH") || desc.contains("派送") || desc.contains("派件") {
            state = "5"
        } else if st.contains("RETURN") || desc.contains("退回") || desc.contains("退签") {
            state = "6"
        } else if st.contains("PROBLEM") || desc.contains("异常") || desc.contains("疑难") {
            state = "2"
        } else if let s = d.state {
            switch s {
            case 1: state = "1"
            case 2: state = "0"
            case 3: state = "3"; checked = true
            case 4: state = "6"
            default: state = "0"
            }
        }
        let finalName = (d.com_name?.isEmpty == false ? d.com_name! : carrierName)
        return ParcelResult(number: d.number ?? number,
                            carrierCode: carrierCode,
                            carrierName: finalName,
                            state: state,
                            isChecked: checked,
                            events: traces,
                            fetchedAt: Date())
    }

    static func fetch(number: String, carrier: ParcelCarrier, phone: String = "") async throws -> ParcelResult {
        var code = carrier.id
        var name = carrier.name
        if carrier == .auto {
            if let auto = await fetchAuto(number: number) {
                code = auto.code
                name = auto.name
            } else if let g = guessCarrier(number: number) {
                code = g.code
                name = g.name
            } else {
                throw ParcelError.unknownCarrier
            }
        }
        let phoneDigits = phone.filter { $0.isNumber }
        let phoneParam = phoneDigits.count > 4 ? String(phoneDigits.suffix(4)) : phoneDigits
        var comps = URLComponents(string: "https://www.kuaidi100.com/query")
        comps?.queryItems = [
            URLQueryItem(name: "type", value: code),
            URLQueryItem(name: "postid", value: number),
            URLQueryItem(name: "temp", value: String(Int.random(in: 0...9999))),
            URLQueryItem(name: "phone", value: phoneParam)
        ]
        guard let url = comps?.url else { throw ParcelError.badResponse }
        await warmUp()
        var lastError: Error = ParcelError.network
        for attempt in 0..<2 {
            var req = makeRequest(url)
            req.timeoutInterval = 15
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await session.data(for: req)
            } catch let e as URLError {
                if e.code == .timedOut { throw ParcelError.timeout }
                lastError = ParcelError.network
                if attempt == 0 { await warmUp(force: true); continue }
                throw ParcelError.network
            } catch {
                throw ParcelError.network
            }
            guard let http = response as? HTTPURLResponse else { throw ParcelError.network }
            if http.statusCode != 200 {
                lastError = ParcelError.network
                if attempt == 0 { await warmUp(force: true); continue }
                throw ParcelError.network
            }
            // 拿 Cookie 过期时接口可能 HTTP 200 但返回 301 非法请求：刷新 Cookie 再试一次
            if attempt == 0,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let rc = obj["returnCode"] as? String, rc == "301" {
                lastError = ParcelError.service(L("查询太频繁或被拦截，请稍后再试"))
                await warmUp(force: true)
                continue
            }
            do {
                return try decodeQuery(data: data, number: number, carrierCode: code, carrierName: name)
            } catch let e as ParcelError {
                // 快递100 对部分单号返回「查无结果」或被限流时，尝试备用源（圆通/申通/顺丰/中通/极兔）
                switch e {
                case .notFound, .network, .service(_):
                    if apizeroCodes[code] != nil {
                        do {
                            return try await fetchApizero(number: number, carrierCode: code, carrierName: name, phone: phoneParam)
                        } catch {
                            if ProcessInfo.processInfo.environment["SHOUBIAN_DEBUG_PARCEL"] == "1" {
                                FileHandle.standardError.write("PARCEL apizero fail code=\(code) number=\(number) err=\(error)\n".data(using: .utf8)!)
                            }
                        }
                    }
                default:
                    break
                }
                throw e
            }
        }
        throw lastError
    }

    static func decodeQuery(data: Data, number: String, carrierCode: String, carrierName: String) throws -> ParcelResult {
        struct Response: Decodable {
            let message: String?
            let nu: String?
            let com: String?
            let state: String?
            let ischeck: String?
            let status: String?
            let data: [Event]?
            let returnCode: String?
        }
        struct Event: Decodable {
            let time: String?
            let ftime: String?
            let context: String?
            let location: String?
        }
        let r: Response
        do {
            r = try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw ParcelError.badResponse
        }
        if let rc = r.returnCode, rc != "200" {
            switch rc {
            case "400": throw ParcelError.unknownCarrier
            case "500": throw ParcelError.notFound
            case "501": throw ParcelError.badNumber
            case "502", "503": throw ParcelError.tooFrequent
            default: throw ParcelError.service(r.message ?? "查询失败，请稍后再试")
            }
        }
        if let st = r.status, st != "200" {
            if let msg = r.message, !msg.isEmpty, msg != "ok" {
                throw ParcelError.service(msg)
            }
        }
        let raw = r.data ?? []
        guard !raw.isEmpty else {
            if let msg = r.message, !msg.isEmpty, msg != "ok" {
                throw ParcelError.service(msg)
            }
            throw ParcelError.notFound
        }
        let events = raw.map { e in
            ParcelEvent(time: e.ftime ?? e.time ?? "", context: e.context ?? "", location: e.location ?? "")
        }.sorted { $0.time > $1.time }
        // 快递100 对查不到的单号（未揽收 / 单号错误 / 隐私面单需要手机尾号）会返回
        // state=3 + 单条 "查无结果"。不能把它当「已签收」，直接提示查不到。
        if events.count == 1 {
            let txt = events[0].context.trimmingCharacters(in: .whitespacesAndNewlines)
            if txt.contains("查无结果") || txt.contains("查询无结果") || txt.contains("无轨迹") || txt.contains("暂无轨迹") {
                throw ParcelError.notFound
            }
        }
        // 同时如果 state=3 但只有「查无结果」等无效记录，上面已处理；其余字段正常解析
        let finalCode = (r.com?.isEmpty == false ? r.com! : carrierCode)
        let finalName: String
        if carrierName == "自动识别" || carrierName.isEmpty {
            finalName = ParcelCarrier.name(for: finalCode)
        } else {
            finalName = carrierName
        }
        return ParcelResult(
            number: (r.nu?.isEmpty == false ? r.nu! : number),
            carrierCode: finalCode,
            carrierName: finalName,
            state: r.state ?? "",
            isChecked: r.ischeck == "1" || r.state == "3",
            events: events,
            fetchedAt: Date()
        )
    }
}

// MARK: - Store

@MainActor
final class ParcelStore: ObservableObject {
    static let historyKey = "shoubian.parcels.v1"

    @Published var number = ""
    @Published var carrier: ParcelCarrier = .auto
    @Published var phoneSuffix = ""
    @Published var remark = ""
    @Published var result: ParcelResult?
    @Published var isQuerying = false
    @Published var errorMessage: String?
    @Published var history: [ParcelHistoryItem] = ParcelStore.loadHistory()
    private var seq = 0

    nonisolated static func normalize(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\t", with: "")
        let allowed = CharacterSet.alphanumerics
        if s.unicodeScalars.contains(where: { !allowed.contains($0) }) {
            let parts = s.components(separatedBy: allowed.inverted).filter { $0.count >= 6 }
            if let best = parts.max(by: { $0.count < $1.count }) { s = best }
        }
        return s.uppercased()
    }

    func query(_ rawNumber: String? = nil) {
        let cleaned = ParcelStore.normalize(rawNumber ?? number)
        if rawNumber != nil { number = rawNumber ?? "" }
        number = cleaned
        guard !cleaned.isEmpty else {
            errorMessage = ParcelError.emptyNumber.localizedDescription
            return
        }
        seq += 1
        let my = seq
        isQuerying = true
        errorMessage = nil
        result = nil
        let chosen = carrier
        Task {
            do {
                let r = try await ParcelAPI.fetch(number: cleaned, carrier: chosen, phone: phoneSuffix)
                guard my == self.seq else { return }
                self.result = r
                self.isQuerying = false
                self.record(r)
            } catch {
                guard my == self.seq else { return }
                self.isQuerying = false
                self.errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    private func record(_ r: ParcelResult) {
        let item = ParcelHistoryItem(
            number: r.number,
            carrierCode: r.carrierCode,
            carrierName: r.carrierName,
            remark: remark.trimmingCharacters(in: .whitespacesAndNewlines),
            status: r.statusText,
            date: Date()
        )
        history.removeAll { $0.number == item.number }
        history.insert(item, at: 0)
        if history.count > 12 { history = Array(history.prefix(12)) }
        saveHistory()
    }

    func requery(_ item: ParcelHistoryItem) {
        if let c = ParcelCarrier.all.first(where: { $0.id == item.carrierCode }) {
            carrier = c
        } else {
            carrier = .auto
        }
        remark = item.remark
        query(item.number)
    }

    func clearResult() {
        seq += 1
        result = nil
        errorMessage = nil
        isQuerying = false
    }

    /// Local sample used for UI previews/screenshots (`--parcel-demo`); no network.
    func loadDemo() {
        seq += 1
        isQuerying = false
        errorMessage = nil
        history = []
        number = "SF1234567890123"
        remark = isEnglishUI ? "Demo parcel" : "演示单号"
        result = ParcelResult(
            number: "SF1234567890123",
            carrierCode: "shunfeng",
            carrierName: L("顺丰速运"),
            state: "5",
            isChecked: false,
            events: [
                ParcelEvent(time: "2026-12-19 04:10:22", context: L("快件已到达【广州天河体育中心营业点】，快递员张师傅正在派送，请保持电话畅通"), location: L("广东省广州市天河区")),
                ParcelEvent(time: "2026-12-18 23:40:15", context: L("快件离开【广州转运中心】，正发往【广州天河体育中心营业点】"), location: L("广东省广州市")),
                ParcelEvent(time: "2026-12-18 19:20:30", context: L("快件已到达【广州转运中心】"), location: L("广东省广州市")),
                ParcelEvent(time: "2026-12-18 15:05:12", context: L("快件离开【深圳宝安转运中心】，正发往【广州转运中心】"), location: L("广东省深圳市")),
                ParcelEvent(time: "2026-12-18 11:32:08", context: L("顺丰速运已收取快件，揽收员：陈师傅"), location: L("广东省深圳市南山区"))
            ],
            fetchedAt: Date()
        )
    }

    func clearHistory() {
        history = []
        saveHistory()
    }

    private func saveHistory() {
        if let d = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(d, forKey: ParcelStore.historyKey)
        }
    }

    static func loadHistory() -> [ParcelHistoryItem] {
        guard let d = UserDefaults.standard.data(forKey: historyKey) else { return [] }
        return (try? JSONDecoder().decode([ParcelHistoryItem].self, from: d)) ?? []
    }
}
