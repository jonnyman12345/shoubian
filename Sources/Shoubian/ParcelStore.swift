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
        case .emptyNumber: return "请输入快递单号"
        case .unknownCarrier: return "未能识别快递公司，请在右侧手动选择快递公司后重试"
        case .notFound: return "查询无结果，请检查单号是否正确；刚寄出的单号可能需要稍等片刻"
        case .badNumber: return "单号格式有误，请检查后重试"
        case .tooFrequent: return "查询太频繁了，请稍后再试"
        case .badResponse: return "返回数据无法解析，请稍后重试"
        case .network: return "网络连接失败，请检查网络后重试"
        case .timeout: return "查询超时，请稍后重试"
        case .service(let m): return m
        }
    }
}

// MARK: - API (快递100 公共查询接口，免 Key)

enum ParcelAPI {
    private static func directSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 25
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        // 快递100 会拦截部分代理出口 IP（返回 301 非法请求），这里固定直连
        config.connectionProxyDictionary = [
            kCFNetworkProxiesHTTPEnable as String: 0,
            kCFNetworkProxiesHTTPSEnable as String: 0,
            kCFNetworkProxiesSOCKSEnable as String: 0
        ]
        return URLSession(configuration: config)
    }

    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    static func fetchAuto(number: String) async -> (code: String, name: String)? {
        var comps = URLComponents(string: "https://www.kuaidi100.com/autonumber/autoComNum")
        comps?.queryItems = [
            URLQueryItem(name: "resultv2", value: "1"),
            URLQueryItem(name: "text", value: number)
        ]
        guard let url = comps?.url else { return nil }
        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 12
        struct Response: Decodable { let auto: [Company]? }
        struct Company: Decodable { let comCode: String?; let name: String? }
        do {
            let (data, _) = try await directSession().data(for: req)
            let r = try JSONDecoder().decode(Response.self, from: data)
            if let c = r.auto?.first, let code = c.comCode, !code.isEmpty {
                return (code, c.name?.isEmpty == false ? c.name! : ParcelCarrier.name(for: code))
            }
        } catch { }
        return nil
    }

    static func fetch(number: String, carrier: ParcelCarrier) async throws -> ParcelResult {
        var code = carrier.id
        var name = carrier.name
        if carrier == .auto {
            if let auto = await fetchAuto(number: number) {
                code = auto.code
                name = auto.name
            } else {
                throw ParcelError.unknownCarrier
            }
        }
        var comps = URLComponents(string: "https://www.kuaidi100.com/query")
        comps?.queryItems = [
            URLQueryItem(name: "type", value: code),
            URLQueryItem(name: "postid", value: number),
            URLQueryItem(name: "temp", value: String(Int.random(in: 0...9999))),
            URLQueryItem(name: "phone", value: "")
        ]
        guard let url = comps?.url else { throw ParcelError.badResponse }
        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("https://www.kuaidi100.com/", forHTTPHeaderField: "Referer")
        req.timeoutInterval = 15
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await directSession().data(for: req)
        } catch let e as URLError {
            if e.code == .timedOut { throw ParcelError.timeout }
            throw ParcelError.network
        } catch {
            throw ParcelError.network
        }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw ParcelError.network
        }
        return try decodeQuery(data: data, number: number, carrierCode: code, carrierName: name)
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
    @Published var remark = ""
    @Published var result: ParcelResult?
    @Published var isQuerying = false
    @Published var errorMessage: String?
    @Published var history: [ParcelHistoryItem] = ParcelStore.loadHistory()
    private var seq = 0

    func query(_ rawNumber: String? = nil) {
        let cleaned = (rawNumber ?? number)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\n", with: "")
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
                let r = try await ParcelAPI.fetch(number: cleaned, carrier: chosen)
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
