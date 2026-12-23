import Foundation
import AppKit
import ImageIO
import PDFKit
import UniformTypeIdentifiers

struct HealthConfig: Equatable {
    var baseURL: String
    var model: String
    var apiKey: String
}

struct HealthError: Error, Equatable {
    let message: String
}

struct HealthReply {
    let content: String
    let finishReason: String?
}

enum HealthAttachmentKind: String, Equatable {
    case image
    case pdfText
    case pdfImages
    case text
}

struct HealthAttachment: Identifiable, Equatable {
    let id: UUID
    var name: String
    var kind: HealthAttachmentKind
    var text: String = ""
    var images: [Data] = []
    var thumbnail: Data?
    var pageInfo: String = ""

    init(id: UUID = UUID(), name: String, kind: HealthAttachmentKind, text: String = "", images: [Data] = [], thumbnail: Data? = nil, pageInfo: String = "") {
        self.id = id
        self.name = name
        self.kind = kind
        self.text = text
        self.images = images
        self.thumbnail = thumbnail
        self.pageInfo = pageInfo
    }

    /// 读取图片或 PDF，转成适合发给视觉模型的 JPEG / 文本。
    static func prepare(url: URL) -> Result<HealthAttachment, HealthError> {
        let ext = url.pathExtension.lowercased()
        let name = url.lastPathComponent
        if ["md", "markdown", "txt", "text"].contains(ext) {
            guard let data = try? Data(contentsOf: url),
                  let raw = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) else {
                return .failure(HealthError(message: LF("无法读取文档：%@", name)))
            }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let capped = trimmed.count > 14000 ? String(trimmed.prefix(14000)) + "\n…（内容较长，已截取前 14000 字）" : trimmed
            return .success(HealthAttachment(name: name, kind: .text, text: capped, thumbnail: nil,
                                             pageInfo: LF("%@ · %@ 字", L("Markdown 文档"), String(trimmed.count))))
        }
        if ext == "pdf" || ext == "ofd" {
            guard let doc = PDFDocument(url: url), doc.pageCount > 0 else {
                return .failure(HealthError(message: LF("无法读取 PDF：%@", name)))
            }
            var pagesText: [String] = []
            for i in 0..<doc.pageCount {
                if let s = doc.page(at: i)?.string?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                    pagesText.append(s)
                }
            }
            let joined = pagesText.joined(separator: "\n\n")
            if joined.count >= 80 {
                let capped = joined.count > 14000 ? String(joined.prefix(14000)) + "\n…（内容较长，已截取前 14000 字）" : joined
                var thumb: Data?
                if let img = doc.page(at: 0)?.thumbnail(of: NSSize(width: 220, height: 220), for: .mediaBox) {
                    thumb = jpegData(from: img, maxEdge: 220, quality: 0.75)
                }
                return .success(HealthAttachment(name: name, kind: .pdfText, text: capped, thumbnail: thumb,
                                                 pageInfo: LF("%@ 页 · 已提取文字", String(doc.pageCount))))
            }
            // 扫描版 PDF：把前 3 页渲染成图片发给视觉模型
            let count = min(doc.pageCount, 3)
            var images: [Data] = []
            for i in 0..<count {
                if let img = doc.page(at: i)?.thumbnail(of: NSSize(width: 1600, height: 1600), for: .mediaBox),
                   let data = jpegData(from: img, maxEdge: 1600, quality: 0.82) {
                    images.append(data)
                }
            }
            guard let first = images.first else {
                return .failure(HealthError(message: LF("PDF 没有可读取的文字或页面：%@", name)))
            }
            return .success(HealthAttachment(name: name, kind: .pdfImages, images: images, thumbnail: first,
                                             pageInfo: LF("%@ 页 · 扫描版，已转成图片", String(doc.pageCount))))
        }
        // 图片（JPG / PNG / HEIC / TIFF…）
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return .failure(HealthError(message: LF("不支持的文件类型：%@（支持 JPG/PNG/HEIC/PDF/MD/TXT）", name)))
        }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary),
              let data = jpegData(from: cg, maxEdge: 1600, quality: 0.82) else {
            return .failure(HealthError(message: LF("图片读取失败：%@", name)))
        }
        return .success(HealthAttachment(name: name, kind: .image, images: [data], thumbnail: data,
                                         pageInfo: LF("%@ × %@", String(cg.width), String(cg.height))))
    }

    static func jpegData(from image: NSImage, maxEdge: CGFloat, quality: CGFloat) -> Data? {
        var rect = NSRect(origin: .zero, size: image.size)
        guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        return jpegData(from: cg, maxEdge: maxEdge, quality: quality)
    }

    static func jpegData(from cg: CGImage, maxEdge: CGFloat, quality: CGFloat) -> Data? {
        var image = cg
        let longest = max(cg.width, cg.height)
        if longest > Int(maxEdge), let ctx = resizeCGImage(cg, maxEdge: Int(maxEdge)) {
            image = ctx
        }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    private static func resizeCGImage(_ cg: CGImage, maxEdge: Int) -> CGImage? {
        let w = cg.width, h = cg.height
        let scale = min(1.0, Double(maxEdge) / Double(max(w, h)))
        let nw = max(1, Int(Double(w) * scale)), nh = max(1, Int(Double(h) * scale))
        guard let ctx = CGContext(data: nil, width: nw, height: nh, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: nw, height: nh))
        return ctx.makeImage()
    }
}

enum HealthEngine {
    static let defaultBaseURL = "http://166.88.99.160:3065/v1"
    static let defaultModel = "Yixue01"

    static let systemPrompt = """
    你是「手边」App 中的健康小助手，由医学大模型提供支持。根据用户的问题以及上传的体检报告、化验单文字或图片，给出谨慎、清晰、可执行的健康参考。

    请遵守：
    1. 只做健康科普和就医参考，不做确诊，不替代医生面诊。
    2. 解读报告时，先说明从图片/文字中识别到的关键指标，再逐项说明异常项目（升高/降低）、常见可能原因；看不清或不确定的数值直接说看不清，不要编造。
    3. 信息不足时，先列出需要补充的信息（年龄、性别、症状、既往病史、检查参考范围、是否空腹等）。
    4. 给出下一步建议：建议挂什么科、可能需要复查什么、生活方式注意事项，以及什么情况下要尽快就医。
    5. 不给出处方药的具体剂量或自行用药方案；用药问题请咨询医生或药师。
    6. 遇到危急情况（胸痛、呼吸困难、意识改变、大出血、严重过敏、高热不退等）明确提醒立即就医或拨打当地急救电话。
    7. 回答用简体中文（用户用英文提问时用英文），先给一句简要结论，再分点解释，最后给行动建议；不要制造恐慌，也不要轻描淡写。
    8. 可以使用简洁的 Markdown 排版（小标题、加粗、列表、表格、引用）提升可读性，不要输出大段代码。
    """

    static func normalizedBase(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    private static func session(timeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 120
        // 直接连接医学模型接口（本机代理可能拦截 / 超时）
        config.connectionProxyDictionary = [:]
        return URLSession(configuration: config)
    }

    private static func errorMessage(from data: Data, status: Int) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let err = obj["error"] as? [String: Any], let m = err["message"] as? String { return m }
            if let m = obj["message"] as? String { return m }
        }
        return String(data: data.prefix(240), encoding: .utf8) ?? ""
    }

    static func testConnection(config: HealthConfig) async -> Result<String, HealthError> {
        let base = normalizedBase(config.baseURL)
        guard let url = URL(string: base + "/models") else {
            return .failure(HealthError(message: L("接口地址格式不正确")))
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 15
        if !config.apiKey.isEmpty { req.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization") }
        do {
            let (data, resp) = try await session(timeout: 15).data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard (200...299).contains(code) else {
                let msg = errorMessage(from: data, status: code)
                if code == 401 || code == 403 { return .failure(HealthError(message: L("API Key 无效或未授权"))) }
                return .failure(HealthError(message: LF("接口返回 HTTP %@：%@", String(code), msg)))
            }
            let ids = ((try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["data"] as? [[String: Any]]) ?? []
            return .success(LF("连接正常（接口有 %@ 个模型）", String(ids.count)))
        } catch {
            return .failure(HealthError(message: LF("连不上接口：%@", error.localizedDescription)))
        }
    }

    /// 流式发送（SSE）：模型每生成一段就回调 delta，避免等待整段回答。
    @MainActor
    static func stream(messages: [[String: Any]], config: HealthConfig,
                       onDelta: @escaping (String) -> Void) async -> Result<HealthReply, HealthError> {
        let base = normalizedBase(config.baseURL)
        guard !base.isEmpty, let url = URL(string: base + "/chat/completions") else {
            return .failure(HealthError(message: L("接口地址格式不正确")))
        }
        let model = config.model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty else { return .failure(HealthError(message: L("模型名称不能为空"))) }
        guard !config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(HealthError(message: L("还没有配置 API Key，请在右侧「接口设置」里填写")))
        }
        let body: [String: Any] = [
            "model": model,
            "messages": messages,
            "temperature": 0.25,
            "max_tokens": 2200,
            "stream": true
        ]
        guard let payload = try? JSONSerialization.data(withJSONObject: body) else {
            return .failure(HealthError(message: L("请求构造失败")))
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 200
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        req.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = payload
        do {
            let (bytes, resp) = try await session(timeout: 200).bytes(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard (200...299).contains(code) else {
                var data = Data()
                for try await byte in bytes {
                    data.append(byte)
                    if data.count >= 4096 { break }
                }
                let msg = errorMessage(from: data, status: code)
                if code == 401 || code == 403 { return .failure(HealthError(message: L("API Key 无效或未授权，请检查右侧接口设置"))) }
                if code == 404 { return .failure(HealthError(message: L("接口地址或模型名称不对（HTTP 404）"))) }
                if code == 429 { return .failure(HealthError(message: L("请求太频繁或额度不足（HTTP 429），请稍后再试"))) }
                return .failure(HealthError(message: LF("接口返回 HTTP %@：%@", String(code), msg)))
            }
            var content = ""
            var finishReason: String?
            var sawDelta = false
            for try await rawLine in bytes.lines {
                let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                if line.isEmpty || !line.hasPrefix("data:") { continue }
                let payloadStr = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                if payloadStr == "[DONE]" { break }
                guard let d = payloadStr.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { continue }
                if let err = obj["error"] as? [String: Any], let m = err["message"] as? String, !m.isEmpty {
                    return .failure(HealthError(message: LF("接口返回错误：%@", m)))
                }
                guard let choices = obj["choices"] as? [[String: Any]], let first = choices.first else { continue }
                if let fr = first["finish_reason"] as? String, !fr.isEmpty { finishReason = fr }
                if let delta = first["delta"] as? [String: Any] {
                    var piece = ""
                    if let s = delta["content"] as? String {
                        piece = s
                    } else if let parts = delta["content"] as? [[String: Any]] {
                        piece = parts.compactMap { $0["text"] as? String }.joined()
                    }
                    if !piece.isEmpty {
                        content += piece
                        sawDelta = true
                        onDelta(piece)
                    }
                } else if let message = first["message"] as? [String: Any] {
                    // 少数兼容接口忽略 stream:true，直接返回完整 message
                    var piece = ""
                    if let s = message["content"] as? String { piece = s }
                    if !piece.isEmpty {
                        content += piece
                        sawDelta = true
                        onDelta(piece)
                    }
                }
            }
            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return .failure(HealthError(message: sawDelta ? L("模型返回了空内容，请重试或换个问法") : L("模型没有返回内容（可确认接口支持流式输出，或稍后重试）")))
            }
            return .success(HealthReply(content: trimmed, finishReason: finishReason))
        } catch is CancellationError {
            return .failure(HealthError(message: L("已停止生成")))
        } catch {
            let ns = error as NSError
            if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled {
                return .failure(HealthError(message: L("已停止生成")))
            }
            return .failure(HealthError(message: LF("请求失败：%@", error.localizedDescription)))
        }
    }

    static func send(messages: [[String: Any]], config: HealthConfig) async -> Result<HealthReply, HealthError> {
        let base = normalizedBase(config.baseURL)
        guard !base.isEmpty, let url = URL(string: base + "/chat/completions") else {
            return .failure(HealthError(message: L("接口地址格式不正确")))
        }
        let model = config.model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty else { return .failure(HealthError(message: L("模型名称不能为空"))) }
        guard !config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(HealthError(message: L("还没有配置 API Key，请在右侧「接口设置」里填写")))
        }
        let body: [String: Any] = [
            "model": model,
            "messages": messages,
            "temperature": 0.25,
            "max_tokens": 2200,
            "stream": false
        ]
        guard let payload = try? JSONSerialization.data(withJSONObject: body) else {
            return .failure(HealthError(message: L("请求构造失败")))
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 200
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = payload
        do {
            let (data, resp) = try await session(timeout: 200).data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard (200...299).contains(code) else {
                let msg = errorMessage(from: data, status: code)
                if code == 401 || code == 403 { return .failure(HealthError(message: L("API Key 无效或未授权，请检查右侧接口设置"))) }
                if code == 404 { return .failure(HealthError(message: L("接口地址或模型名称不对（HTTP 404）"))) }
                if code == 429 { return .failure(HealthError(message: L("请求太频繁或额度不足（HTTP 429），请稍后再试"))) }
                return .failure(HealthError(message: LF("接口返回 HTTP %@：%@", String(code), msg)))
            }
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = obj["choices"] as? [[String: Any]],
                  let first = choices.first,
                  let message = first["message"] as? [String: Any] else {
                return .failure(HealthError(message: L("模型返回格式无法识别")))
            }
            var content = ""
            if let s = message["content"] as? String {
                content = s
            } else if let parts = message["content"] as? [[String: Any]] {
                content = parts.compactMap { $0["text"] as? String }.joined()
            }
            content = content.trimmingCharacters(in: .whitespacesAndNewlines)
            if content.isEmpty {
                return .failure(HealthError(message: L("模型返回了空内容，请重试或换个问法")))
            }
            return .success(HealthReply(content: content, finishReason: first["finish_reason"] as? String))
        } catch is CancellationError {
            return .failure(HealthError(message: L("已停止生成")))
        } catch {
            let ns = error as NSError
            if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled {
                return .failure(HealthError(message: L("已停止生成")))
            }
            return .failure(HealthError(message: LF("请求失败：%@", error.localizedDescription)))
        }
    }
}
