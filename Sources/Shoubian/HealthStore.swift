import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum HealthRole: String {
    case user
    case assistant
}

struct HealthMessage: Identifiable, Equatable {
    let id: UUID
    let role: HealthRole
    var text: String
    var attachments: [HealthAttachment]
    let date: Date
    var isWelcome: Bool = false

    init(id: UUID = UUID(), role: HealthRole, text: String, attachments: [HealthAttachment] = [], date: Date = Date(), isWelcome: Bool = false) {
        self.id = id
        self.role = role
        self.text = text
        self.attachments = attachments
        self.date = date
        self.isWelcome = isWelcome
    }
}

@MainActor
final class HealthStore: ObservableObject {
    static let keyBaseURL = "shoubian.health.baseURL"
    static let keyModel = "shoubian.health.model"
    static let keyAPIKey = "shoubian.health.apiKey"

    @Published var messages: [HealthMessage] = []
    @Published var input: String = ""
    @Published var pending: [HealthAttachment] = []
    @Published var isSending = false
    @Published var streamRevision = 0
    @Published var isPreparing = false
    @Published var errorMessage: String?
    @Published var attachmentError: String?
    @Published var testMessage = ""
    @Published var isTesting = false
    @Published var showSettings = false

    @Published var baseURL: String {
        didSet { UserDefaults.standard.set(baseURL, forKey: Self.keyBaseURL) }
    }
    @Published var model: String {
        didSet { UserDefaults.standard.set(model, forKey: Self.keyModel) }
    }
    @Published var apiKey: String {
        didSet { UserDefaults.standard.set(apiKey, forKey: Self.keyAPIKey) }
    }

    private var requestTask: Task<Void, Never>?
    private var requestSeq = 0

    init() {
        let d = UserDefaults.standard
        let bundled = Self.bundledDefaults()
        let bundledBase = (bundled["baseURL"] as? String) ?? HealthEngine.defaultBaseURL
        let bundledModel = (bundled["model"] as? String) ?? HealthEngine.defaultModel
        let bundledKey = (bundled["apiKey"] as? String) ?? ""
        let savedBase = d.string(forKey: Self.keyBaseURL) ?? ""
        let savedModel = d.string(forKey: Self.keyModel) ?? ""
        let savedKey = d.string(forKey: Self.keyAPIKey) ?? ""
        baseURL = savedBase.isEmpty ? bundledBase : savedBase
        model = savedModel.isEmpty ? bundledModel : savedModel
        apiKey = !savedKey.isEmpty ? savedKey : (!bundledKey.isEmpty ? bundledKey : (ProcessInfo.processInfo.environment["SHOUBIAN_HEALTH_KEY"] ?? ""))
    }

    /// 构建时打进 app 的默认接入信息（Resources/health-defaults.json，不提交到 git）。
    private static func bundledDefaults() -> [String: Any] {
        guard let url = Bundle.main.url(forResource: "health-defaults", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return obj
    }

    var config: HealthConfig {
        HealthConfig(baseURL: baseURL, model: model, apiKey: apiKey)
    }

    func saveSettings() {
        let d = UserDefaults.standard
        d.set(baseURL, forKey: Self.keyBaseURL)
        d.set(model, forKey: Self.keyModel)
        d.set(apiKey, forKey: Self.keyAPIKey)
        testMessage = L("设置已保存")
    }

    func testConnection() {
        guard !isTesting else { return }
        isTesting = true
        testMessage = L("正在测试连接…")
        let cfg = config
        Task { [weak self] in
            let result = await HealthEngine.testConnection(config: cfg)
            guard let self else { return }
            self.isTesting = false
            switch result {
            case .success(let msg):
                self.testMessage = "✓ " + msg
            case .failure(let err):
                self.testMessage = "✗ " + err.message
            }
        }
    }

    // MARK: - Attachments

    func chooseFiles() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.image, .pdf, .plainText, UTType(filenameExtension: "md") ?? .plainText]
        p.allowsOtherFileTypes = true
        p.allowsMultipleSelection = true
        p.canChooseDirectories = false
        p.title = L("选择体检报告或化验单")
        p.prompt = L("添加")
        if p.runModal() == .OK {
            addFiles(urls: p.urls)
        }
    }

    func addFiles(urls: [URL]) {
        guard !urls.isEmpty else { return }
        if pending.count >= 6 {
            attachmentError = L("最多添加 6 个附件")
            return
        }
        let room = 6 - pending.count
        let toAdd = Array(urls.prefix(room))
        if urls.count > room {
            attachmentError = L("最多添加 6 个附件，多余的已忽略")
        } else {
            attachmentError = nil
        }
        isPreparing = true
        Task { [weak self] in
            let parsed = await Task.detached(priority: .userInitiated) { () -> [(URL, Result<HealthAttachment, HealthError>)] in
                toAdd.map { ($0, HealthAttachment.prepare(url: $0)) }
            }.value
            guard let self else { return }
            var errs: [String] = []
            for (_, res) in parsed {
                switch res {
                case .success(let att): self.pending.append(att)
                case .failure(let err): errs.append(err.message)
                }
            }
            self.attachmentError = errs.isEmpty ? self.attachmentError : errs.joined(separator: "；")
            self.isPreparing = false
        }
    }

    func removePending(id: UUID) {
        pending.removeAll { $0.id == id }
        if pending.count < 6 { attachmentError = nil }
    }

    // MARK: - Sending

    func send() {
        let q = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let atts = pending
        if q.isEmpty && atts.isEmpty { return }
        guard !isSending else { return }
        input = ""
        pending = []
        attachmentError = nil
        performSend(question: q, attachments: atts)
    }

    func retryLast() {
        guard !isSending, let idx = messages.lastIndex(where: { $0.role == .user }) else { return }
        let u = messages[idx]
        messages.removeSubrange(idx..<messages.count)
        errorMessage = nil
        performSend(question: u.text, attachments: u.attachments)
    }

    private func performSend(question: String, attachments: [HealthAttachment]) {
        errorMessage = nil
        let userMessage = HealthMessage(role: .user, text: question, attachments: attachments)
        messages.append(userMessage)
        let apiMessages = buildAPIMessages(history: messages, currentUserID: userMessage.id)
        let cfg = config
        requestSeq += 1
        let seq = requestSeq
        isSending = true
        streamRevision += 1
        requestTask = Task { [weak self] in
            var assistantID: UUID?
            let result = await HealthEngine.stream(messages: apiMessages, config: cfg) { [weak self] piece in
                guard let self, seq == self.requestSeq else { return }
                if let id = assistantID, let idx = self.messages.firstIndex(where: { $0.id == id }) {
                    self.messages[idx].text += piece
                } else {
                    let msg = HealthMessage(role: .assistant, text: piece)
                    assistantID = msg.id
                    self.messages.append(msg)
                }
                self.streamRevision += 1
            }
            guard let self, seq == self.requestSeq else { return }
            self.isSending = false
            self.requestTask = nil
            switch result {
            case .success(let reply):
                if let id = assistantID, let idx = self.messages.firstIndex(where: { $0.id == id }) {
                    self.messages[idx].text = reply.content
                } else {
                    self.messages.append(HealthMessage(role: .assistant, text: reply.content))
                }
                self.streamRevision += 1
            case .failure(let err):
                if err.message == L("已停止生成") {
                    if let id = assistantID, let idx = self.messages.firstIndex(where: { $0.id == id }) {
                        if self.messages[idx].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            self.messages[idx].text = L("已停止生成。可以继续追问或重新发送。")
                        } else {
                            self.messages[idx].text += "\n\n" + L("已停止生成。")
                        }
                    } else {
                        self.messages.append(HealthMessage(role: .assistant, text: L("已停止生成。可以继续追问或重新发送。"), isWelcome: true))
                    }
                } else {
                    self.errorMessage = err.message
                }
                self.streamRevision += 1
            }
        }
    }

    func cancel() {
        guard isSending else { return }
        requestSeq += 1
        requestTask?.cancel()
        requestTask = nil
        isSending = false
    }

    func reset() {
        requestSeq += 1
        requestTask?.cancel()
        requestTask = nil
        isSending = false
        messages = []
        input = ""
        pending = []
        errorMessage = nil
        attachmentError = nil
    }

    private func buildAPIMessages(history: [HealthMessage], currentUserID: UUID) -> [[String: Any]] {
        var out: [[String: Any]] = [["role": "system", "content": HealthEngine.systemPrompt]]
        for m in history.suffix(12) {
            if m.role == .assistant {
                out.append(["role": "assistant", "content": m.text])
                continue
            }
            if m.id == currentUserID {
                out.append(["role": "user", "content": buildUserContent(question: m.text, attachments: m.attachments)])
            } else {
                var text = m.text
                if !m.attachments.isEmpty {
                    let names = m.attachments.map { $0.name }.joined(separator: "、")
                    text += (text.isEmpty ? "" : "\n") + "（上一条消息中用户曾上传附件：\(names)）"
                }
                out.append(["role": "user", "content": text])
            }
        }
        return out
    }

    private func buildUserContent(question: String, attachments: [HealthAttachment]) -> Any {
        var textParts: [String] = []
        var images: [Data] = []
        let trimmedQ = question.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedQ.isEmpty {
            textParts.append("请帮我解读这份体检报告或化验单，指出需要关注的异常指标，并给出下一步建议。")
        } else {
            textParts.append(trimmedQ)
        }
        for att in attachments {
            switch att.kind {
            case .pdfText:
                textParts.append("【附件：\(att.name)（\(att.pageInfo)）】\n\(att.text)")
            case .image:
                textParts.append("【附件图片：\(att.name)】请先识别图片中的报告内容，再结合问题解读。")
                if let d = att.images.first { images.append(d) }
            case .pdfImages:
                let n = att.images.count
                textParts.append("【附件：\(att.name)（\(att.pageInfo)，共 \(n) 张图片）】请逐页识别报告内容后解读。")
                images.append(contentsOf: att.images)
            case .text:
                textParts.append("【附件文档：\(att.name)（\(att.pageInfo)）】\n\(att.text)")
            }
        }
        let fullText = textParts.joined(separator: "\n\n")
        if images.isEmpty { return fullText }
        var parts: [[String: Any]] = [["type": "text", "text": fullText]]
        for data in images {
            let b64 = data.base64EncodedString()
            parts.append(["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(b64)"]])
        }
        return parts
    }

    /// CLI / 自检用：构造与正常发送一致的 API 消息（含附件转图片/文字）。
    func makeTestMessages(question: String, attachments: [HealthAttachment]) -> [[String: Any]] {
        let m = HealthMessage(role: .user, text: question, attachments: attachments)
        return buildAPIMessages(history: [m], currentUserID: m.id)
    }

    // MARK: - Demo

    func fillQuick(_ q: String) {
        input = q
    }

    func loadDemo() {
        reset()
        let thumb = makeDemoReportThumbnail()
        let en = isEnglishUI
        let att = HealthAttachment(name: en ? "Annual-Health-Report-Sample.pdf" : "年度体检报告-示例.pdf",
                                   kind: .pdfText, text: "", thumbnail: thumb,
                                   pageInfo: LF("%@ 页 · 已提取文字", "2"))
        let userText = en ? "Please review this medical report — which results should I pay attention to?"
            : "帮我看看这份体检报告，有哪些指标需要注意？"
        messages.append(HealthMessage(role: .user, text: userText, attachments: [att], date: Date().addingTimeInterval(-120)))
        let reply = en ? """
        ### Conclusion
        This sample report has **no critical values** requiring immediate action, but **3 items** are worth rechecking or improving.

        ### Key results
        | Item | Result | Reference | Note |
        |---|---|---|---|
        | Total cholesterol | 6.1 mmol/L ↑ | < 5.2 | Slightly high |
        | Uric acid | 480 μmol/L ↑ | 208–428 | Elevated |
        | Fasting glucose | 5.9 mmol/L | 3.9–6.1 | Near upper limit |

        ### Next steps
        1. Bring the full report to a GP or internal medicine clinic so a doctor can interpret it with your age, sex, symptoms and history.
        2. Adjust diet and exercise for 2–3 months, then recheck lipids, uric acid and glucose.
        3. Seek care immediately for chest pain, tightness, breathing difficulty or obvious swelling.

        > This is a health reference and cannot replace a doctor's in-person assessment.
        """ : """
        ### 结论
        这份示例报告有 **3 项** 建议复查或改善，没有需要立即处理的危急值。

        ### 重点指标
        | 项目 | 结果 | 参考范围 | 提示 |
        |---|---|---|---|
        | 总胆固醇 | 6.1 mmol/L ↑ | < 5.2 | 略高 |
        | 尿酸 | 480 μmol/L ↑ | 208–428 | 偏高 |
        | 空腹血糖 | 5.9 mmol/L | 3.9–6.1 | 接近上限 |

        ### 下一步建议
        1. 带着完整报告去全科或内科门诊，由医生结合年龄、性别、症状和既往病史判断。
        2. 先通过饮食和运动调整 2–3 个月，再复查血脂、尿酸和血糖。
        3. 如果出现胸痛、胸闷、呼吸困难或明显水肿，请立即就医。

        > 以上为健康参考，不能替代医生面诊。
        """
        messages.append(HealthMessage(role: .assistant, text: reply, date: Date().addingTimeInterval(-60)))
    }

    private func makeDemoReportThumbnail() -> Data? {
        let size = NSSize(width: 180, height: 230)
        let img = NSImage(size: size)
        img.lockFocus()
        NSColor(calibratedWhite: 0.98, alpha: 1).setFill()
        NSRect(origin: .zero, size: size).fill()
        NSColor(calibratedRed: 0.06, green: 0.62, blue: 0.43, alpha: 1).setFill()
        NSRect(x: 0, y: 196, width: 180, height: 34).fill()
        let title = "体检报告"
        title.draw(at: NSPoint(x: 14, y: 204), withAttributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
            .foregroundColor: NSColor.white
        ])
        let lines: [CGFloat] = [128, 96, 140, 112, 134, 88, 120, 102]
        for (i, w) in lines.enumerated() {
            NSColor(calibratedWhite: i % 3 == 1 ? 0.80 : 0.87, alpha: 1).setFill()
            NSRect(x: 14, y: 166 - CGFloat(i) * 19, width: w, height: 5).fill()
        }
        img.unlockFocus()
        return HealthAttachment.jpegData(from: img, maxEdge: 360, quality: 0.82)
    }
}
