import Foundation

// MARK: - 语言目录

/// 录音识别语言（Whisper 语言代码；nil = 自动检测）。
struct MeetingLanguage: Identifiable, Equatable {
    let code: String?
    let zh: String
    let en: String
    var id: String { code ?? "auto" }
    var displayName: String { isEnglishUI ? en : zh }

    static let auto = MeetingLanguage(code: nil, zh: "自动检测", en: "Auto detect")

    static let common: [MeetingLanguage] = [
        .auto,
        MeetingLanguage(code: "zh", zh: "中文", en: "Chinese"),
        MeetingLanguage(code: "en", zh: "English", en: "English"),
        MeetingLanguage(code: "ja", zh: "日本語", en: "Japanese"),
        MeetingLanguage(code: "ko", zh: "한국어", en: "Korean"),
        MeetingLanguage(code: "fr", zh: "Français", en: "French"),
        MeetingLanguage(code: "de", zh: "Deutsch", en: "German"),
        MeetingLanguage(code: "es", zh: "Español", en: "Spanish"),
        MeetingLanguage(code: "pt", zh: "Português", en: "Portuguese"),
        MeetingLanguage(code: "it", zh: "Italiano", en: "Italian"),
        MeetingLanguage(code: "ru", zh: "Русский", en: "Russian"),
        MeetingLanguage(code: "ar", zh: "العربية", en: "Arabic"),
        MeetingLanguage(code: "hi", zh: "हिन्दी", en: "Hindi"),
        MeetingLanguage(code: "th", zh: "ไทย", en: "Thai"),
        MeetingLanguage(code: "vi", zh: "Tiếng Việt", en: "Vietnamese"),
        MeetingLanguage(code: "id", zh: "Bahasa Indonesia", en: "Indonesian"),
        MeetingLanguage(code: "tr", zh: "Türkçe", en: "Turkish"),
        MeetingLanguage(code: "nl", zh: "Nederlands", en: "Dutch")
    ]

    /// Whisper 支持的其他语言（约 90 种）。
    static let more: [MeetingLanguage] = [
        MeetingLanguage(code: "uk", zh: "Українська", en: "Ukrainian"),
        MeetingLanguage(code: "pl", zh: "Polski", en: "Polish"),
        MeetingLanguage(code: "cs", zh: "Čeština", en: "Czech"),
        MeetingLanguage(code: "sk", zh: "Slovenčina", en: "Slovak"),
        MeetingLanguage(code: "hu", zh: "Magyar", en: "Hungarian"),
        MeetingLanguage(code: "ro", zh: "Română", en: "Romanian"),
        MeetingLanguage(code: "bg", zh: "Български", en: "Bulgarian"),
        MeetingLanguage(code: "el", zh: "Ελληνικά", en: "Greek"),
        MeetingLanguage(code: "sv", zh: "Svenska", en: "Swedish"),
        MeetingLanguage(code: "da", zh: "Dansk", en: "Danish"),
        MeetingLanguage(code: "no", zh: "Norsk", en: "Norwegian"),
        MeetingLanguage(code: "nn", zh: "Nynorsk", en: "Norwegian Nynorsk"),
        MeetingLanguage(code: "fi", zh: "Suomi", en: "Finnish"),
        MeetingLanguage(code: "et", zh: "Eesti", en: "Estonian"),
        MeetingLanguage(code: "lv", zh: "Latviešu", en: "Latvian"),
        MeetingLanguage(code: "lt", zh: "Lietuvių", en: "Lithuanian"),
        MeetingLanguage(code: "sr", zh: "Српски", en: "Serbian"),
        MeetingLanguage(code: "hr", zh: "Hrvatski", en: "Croatian"),
        MeetingLanguage(code: "sl", zh: "Slovenščina", en: "Slovenian"),
        MeetingLanguage(code: "ca", zh: "Català", en: "Catalan"),
        MeetingLanguage(code: "he", zh: "עברית", en: "Hebrew"),
        MeetingLanguage(code: "fa", zh: "فارسی", en: "Persian"),
        MeetingLanguage(code: "ur", zh: "اردو", en: "Urdu"),
        MeetingLanguage(code: "bn", zh: "বাংলা", en: "Bengali"),
        MeetingLanguage(code: "ta", zh: "தமிழ்", en: "Tamil"),
        MeetingLanguage(code: "te", zh: "తెలుగు", en: "Telugu"),
        MeetingLanguage(code: "ml", zh: "മലയാളം", en: "Malayalam"),
        MeetingLanguage(code: "kn", zh: "ಕನ್ನಡ", en: "Kannada"),
        MeetingLanguage(code: "gu", zh: "ગુજરાતી", en: "Gujarati"),
        MeetingLanguage(code: "pa", zh: "ਪੰਜਾਬੀ", en: "Punjabi"),
        MeetingLanguage(code: "mr", zh: "मराठी", en: "Marathi"),
        MeetingLanguage(code: "ne", zh: "नेपाली", en: "Nepali"),
        MeetingLanguage(code: "si", zh: "සිංහල", en: "Sinhala"),
        MeetingLanguage(code: "sw", zh: "Kiswahili", en: "Swahili"),
        MeetingLanguage(code: "am", zh: "አማርኛ", en: "Amharic"),
        MeetingLanguage(code: "af", zh: "Afrikaans", en: "Afrikaans"),
        MeetingLanguage(code: "sq", zh: "Shqip", en: "Albanian"),
        MeetingLanguage(code: "hy", zh: "Հայերեն", en: "Armenian"),
        MeetingLanguage(code: "ka", zh: "ქართული", en: "Georgian"),
        MeetingLanguage(code: "kk", zh: "Қазақша", en: "Kazakh"),
        MeetingLanguage(code: "uz", zh: "Oʻzbekcha", en: "Uzbek"),
        MeetingLanguage(code: "az", zh: "Azərbaycan", en: "Azerbaijani"),
        MeetingLanguage(code: "mn", zh: "Монгол", en: "Mongolian"),
        MeetingLanguage(code: "be", zh: "Беларуская", en: "Belarusian"),
        MeetingLanguage(code: "bs", zh: "Bosanski", en: "Bosnian"),
        MeetingLanguage(code: "mk", zh: "Македонски", en: "Macedonian"),
        MeetingLanguage(code: "gl", zh: "Galego", en: "Galician"),
        MeetingLanguage(code: "is", zh: "Íslenska", en: "Icelandic"),
        MeetingLanguage(code: "mt", zh: "Malti", en: "Maltese"),
        MeetingLanguage(code: "cy", zh: "Cymraeg", en: "Welsh"),
        MeetingLanguage(code: "eu", zh: "Euskara", en: "Basque"),
        MeetingLanguage(code: "br", zh: "Brezhoneg", en: "Breton"),
        MeetingLanguage(code: "oc", zh: "Occitan", en: "Occitan"),
        MeetingLanguage(code: "la", zh: "Latina", en: "Latin"),
        MeetingLanguage(code: "eo", zh: "Esperanto", en: "Esperanto"),
        MeetingLanguage(code: "tl", zh: "Filipino", en: "Filipino"),
        MeetingLanguage(code: "my", zh: "မြန်မာ", en: "Burmese"),
        MeetingLanguage(code: "km", zh: "ខ្មែរ", en: "Khmer"),
        MeetingLanguage(code: "lo", zh: "ລາວ", en: "Lao"),
        MeetingLanguage(code: "ms", zh: "Bahasa Melayu", en: "Malay"),
        MeetingLanguage(code: "yue", zh: "粵語", en: "Cantonese"),
        MeetingLanguage(code: "su", zh: "Basa Sunda", en: "Sundanese"),
        MeetingLanguage(code: "jw", zh: "Basa Jawa", en: "Javanese"),
        MeetingLanguage(code: "mg", zh: "Malagasy", en: "Malagasy"),
        MeetingLanguage(code: "ha", zh: "Hausa", en: "Hausa"),
        MeetingLanguage(code: "yo", zh: "Yorùbá", en: "Yoruba"),
        MeetingLanguage(code: "sn", zh: "ChiShona", en: "Shona"),
        MeetingLanguage(code: "so", zh: "Soomaali", en: "Somali"),
        MeetingLanguage(code: "rw", zh: "Kinyarwanda", en: "Kinyarwanda"),
        MeetingLanguage(code: "ln", zh: "Lingála", en: "Lingala"),
        MeetingLanguage(code: "ht", zh: "Kreyòl ayisyen", en: "Haitian Creole"),
        MeetingLanguage(code: "haw", zh: "ʻŌlelo Hawaiʻi", en: "Hawaiian"),
        MeetingLanguage(code: "mi", zh: "Te Reo Māori", en: "Māori"),
        MeetingLanguage(code: "sm", zh: "Gagana Samoa", en: "Samoan"),
        MeetingLanguage(code: "sa", zh: "Saṃskṛtam", en: "Sanskrit"),
        MeetingLanguage(code: "ps", zh: "پښتو", en: "Pashto"),
        MeetingLanguage(code: "sd", zh: "سنڌي", en: "Sindhi"),
        MeetingLanguage(code: "yi", zh: "ייִדיש", en: "Yiddish"),
        MeetingLanguage(code: "bo", zh: "བོད་སྐད་", en: "Tibetan"),
        MeetingLanguage(code: "ug", zh: "ئۇيغۇرچە", en: "Uyghur"),
        MeetingLanguage(code: "tt", zh: "Татарча", en: "Tatar"),
        MeetingLanguage(code: "ba", zh: "Башҡортса", en: "Bashkir"),
        MeetingLanguage(code: "tk", zh: "Türkmençe", en: "Turkmen"),
        MeetingLanguage(code: "lb", zh: "Lëtzebuergesch", en: "Luxembourgish"),
        MeetingLanguage(code: "fo", zh: "Føroyskt", en: "Faroese")
    ]

    static let all: [MeetingLanguage] = common + more
}

/// 译文目标语言（code 用于 Google / MyMemory；promptName 用于大模型提示）。
struct MeetingTarget: Identifiable, Equatable {
    let code: String
    let promptName: String
    let zh: String
    let en: String
    var id: String { code }
    var displayName: String { isEnglishUI ? en : zh }
    var isNone: Bool { code == "none" }

    static let none = MeetingTarget(code: "none", promptName: "", zh: "不翻译", en: "Don't translate")

    static let common: [MeetingTarget] = [
        .none,
        MeetingTarget(code: "zh-CN", promptName: "Simplified Chinese", zh: "中文（简体）", en: "Chinese (Simplified)"),
        MeetingTarget(code: "zh-TW", promptName: "Traditional Chinese", zh: "中文（繁體）", en: "Chinese (Traditional)"),
        MeetingTarget(code: "en", promptName: "English", zh: "English", en: "English"),
        MeetingTarget(code: "ja", promptName: "Japanese", zh: "日本語", en: "Japanese"),
        MeetingTarget(code: "ko", promptName: "Korean", zh: "한국어", en: "Korean"),
        MeetingTarget(code: "fr", promptName: "French", zh: "Français", en: "French"),
        MeetingTarget(code: "de", promptName: "German", zh: "Deutsch", en: "German"),
        MeetingTarget(code: "es", promptName: "Spanish", zh: "Español", en: "Spanish"),
        MeetingTarget(code: "pt", promptName: "Portuguese", zh: "Português", en: "Portuguese"),
        MeetingTarget(code: "it", promptName: "Italian", zh: "Italiano", en: "Italian"),
        MeetingTarget(code: "nl", promptName: "Dutch", zh: "Nederlands", en: "Dutch"),
        MeetingTarget(code: "ru", promptName: "Russian", zh: "Русский", en: "Russian"),
        MeetingTarget(code: "uk", promptName: "Ukrainian", zh: "Українська", en: "Ukrainian"),
        MeetingTarget(code: "ar", promptName: "Arabic", zh: "العربية", en: "Arabic"),
        MeetingTarget(code: "tr", promptName: "Turkish", zh: "Türkçe", en: "Turkish"),
        MeetingTarget(code: "hi", promptName: "Hindi", zh: "हिन्दी", en: "Hindi"),
        MeetingTarget(code: "th", promptName: "Thai", zh: "ไทย", en: "Thai"),
        MeetingTarget(code: "vi", promptName: "Vietnamese", zh: "Tiếng Việt", en: "Vietnamese"),
        MeetingTarget(code: "id", promptName: "Indonesian", zh: "Bahasa Indonesia", en: "Indonesian")
    ]

    static let more: [MeetingTarget] = [
        MeetingTarget(code: "he", promptName: "Hebrew", zh: "עברית", en: "Hebrew"),
        MeetingTarget(code: "fa", promptName: "Persian", zh: "فارسی", en: "Persian"),
        MeetingTarget(code: "ur", promptName: "Urdu", zh: "اردو", en: "Urdu"),
        MeetingTarget(code: "bn", promptName: "Bengali", zh: "বাংলা", en: "Bengali"),
        MeetingTarget(code: "ta", promptName: "Tamil", zh: "தமிழ்", en: "Tamil"),
        MeetingTarget(code: "te", promptName: "Telugu", zh: "తెలుగు", en: "Telugu"),
        MeetingTarget(code: "ml", promptName: "Malayalam", zh: "മലയാളം", en: "Malayalam"),
        MeetingTarget(code: "kn", promptName: "Kannada", zh: "ಕನ್ನಡ", en: "Kannada"),
        MeetingTarget(code: "gu", promptName: "Gujarati", zh: "ગુજરાતી", en: "Gujarati"),
        MeetingTarget(code: "pa", promptName: "Punjabi", zh: "ਪੰਜਾਬੀ", en: "Punjabi"),
        MeetingTarget(code: "mr", promptName: "Marathi", zh: "मराठी", en: "Marathi"),
        MeetingTarget(code: "ne", promptName: "Nepali", zh: "नेपाली", en: "Nepali"),
        MeetingTarget(code: "si", promptName: "Sinhala", zh: "සිංහල", en: "Sinhala"),
        MeetingTarget(code: "sw", promptName: "Swahili", zh: "Kiswahili", en: "Swahili"),
        MeetingTarget(code: "am", promptName: "Amharic", zh: "አማርኛ", en: "Amharic"),
        MeetingTarget(code: "af", promptName: "Afrikaans", zh: "Afrikaans", en: "Afrikaans"),
        MeetingTarget(code: "sq", promptName: "Albanian", zh: "Shqip", en: "Albanian"),
        MeetingTarget(code: "hy", promptName: "Armenian", zh: "Հայերեն", en: "Armenian"),
        MeetingTarget(code: "ka", promptName: "Georgian", zh: "ქართული", en: "Georgian"),
        MeetingTarget(code: "kk", promptName: "Kazakh", zh: "Қазақша", en: "Kazakh"),
        MeetingTarget(code: "uz", promptName: "Uzbek", zh: "Oʻzbekcha", en: "Uzbek"),
        MeetingTarget(code: "az", promptName: "Azerbaijani", zh: "Azərbaycan", en: "Azerbaijani"),
        MeetingTarget(code: "mn", promptName: "Mongolian", zh: "Монгол", en: "Mongolian"),
        MeetingTarget(code: "be", promptName: "Belarusian", zh: "Беларуская", en: "Belarusian"),
        MeetingTarget(code: "bs", promptName: "Bosnian", zh: "Bosanski", en: "Bosnian"),
        MeetingTarget(code: "mk", promptName: "Macedonian", zh: "Македонски", en: "Macedonian"),
        MeetingTarget(code: "gl", promptName: "Galician", zh: "Galego", en: "Galician"),
        MeetingTarget(code: "is", promptName: "Icelandic", zh: "Íslenska", en: "Icelandic"),
        MeetingTarget(code: "mt", promptName: "Maltese", zh: "Malti", en: "Maltese"),
        MeetingTarget(code: "cy", promptName: "Welsh", zh: "Cymraeg", en: "Welsh"),
        MeetingTarget(code: "la", promptName: "Latin", zh: "Latina", en: "Latin"),
        MeetingTarget(code: "eo", promptName: "Esperanto", zh: "Esperanto", en: "Esperanto"),
        MeetingTarget(code: "tl", promptName: "Filipino", zh: "Filipino", en: "Filipino"),
        MeetingTarget(code: "my", promptName: "Burmese", zh: "မြန်မာ", en: "Burmese"),
        MeetingTarget(code: "km", promptName: "Khmer", zh: "ខ្មែរ", en: "Khmer"),
        MeetingTarget(code: "lo", promptName: "Lao", zh: "ລາວ", en: "Lao"),
        MeetingTarget(code: "ms", promptName: "Malay", zh: "Bahasa Melayu", en: "Malay"),
        MeetingTarget(code: "cs", promptName: "Czech", zh: "Čeština", en: "Czech"),
        MeetingTarget(code: "sk", promptName: "Slovak", zh: "Slovenčina", en: "Slovak"),
        MeetingTarget(code: "hu", promptName: "Hungarian", zh: "Magyar", en: "Hungarian"),
        MeetingTarget(code: "ro", promptName: "Romanian", zh: "Română", en: "Romanian"),
        MeetingTarget(code: "bg", promptName: "Bulgarian", zh: "Български", en: "Bulgarian"),
        MeetingTarget(code: "el", promptName: "Greek", zh: "Ελληνικά", en: "Greek"),
        MeetingTarget(code: "sv", promptName: "Swedish", zh: "Svenska", en: "Swedish"),
        MeetingTarget(code: "da", promptName: "Danish", zh: "Dansk", en: "Danish"),
        MeetingTarget(code: "no", promptName: "Norwegian", zh: "Norsk", en: "Norwegian"),
        MeetingTarget(code: "fi", promptName: "Finnish", zh: "Suomi", en: "Finnish"),
        MeetingTarget(code: "et", promptName: "Estonian", zh: "Eesti", en: "Estonian"),
        MeetingTarget(code: "lv", promptName: "Latvian", zh: "Latviešu", en: "Latvian"),
        MeetingTarget(code: "lt", promptName: "Lithuanian", zh: "Lietuvių", en: "Lithuanian"),
        MeetingTarget(code: "sr", promptName: "Serbian", zh: "Српски", en: "Serbian"),
        MeetingTarget(code: "hr", promptName: "Croatian", zh: "Hrvatski", en: "Croatian"),
        MeetingTarget(code: "sl", promptName: "Slovenian", zh: "Slovenščina", en: "Slovenian"),
        MeetingTarget(code: "ca", promptName: "Catalan", zh: "Català", en: "Catalan"),
        MeetingTarget(code: "ht", promptName: "Haitian Creole", zh: "Kreyòl ayisyen", en: "Haitian Creole"),
        MeetingTarget(code: "jw", promptName: "Javanese", zh: "Basa Jawa", en: "Javanese"),
        MeetingTarget(code: "su", promptName: "Sundanese", zh: "Basa Sunda", en: "Sundanese"),
        MeetingTarget(code: "ceb", promptName: "Cebuano", zh: "Cebuano", en: "Cebuano"),
        MeetingTarget(code: "ha", promptName: "Hausa", zh: "Hausa", en: "Hausa"),
        MeetingTarget(code: "yo", promptName: "Yoruba", zh: "Yorùbá", en: "Yoruba"),
        MeetingTarget(code: "ig", promptName: "Igbo", zh: "Igbo", en: "Igbo"),
        MeetingTarget(code: "zu", promptName: "Zulu", zh: "isiZulu", en: "Zulu"),
        MeetingTarget(code: "xh", promptName: "Xhosa", zh: "isiXhosa", en: "Xhosa"),
        MeetingTarget(code: "st", promptName: "Sesotho", zh: "Sesotho", en: "Sesotho"),
        MeetingTarget(code: "sn", promptName: "Shona", zh: "ChiShona", en: "Shona"),
        MeetingTarget(code: "rw", promptName: "Kinyarwanda", zh: "Kinyarwanda", en: "Kinyarwanda"),
        MeetingTarget(code: "mg", promptName: "Malagasy", zh: "Malagasy", en: "Malagasy"),
        MeetingTarget(code: "mi", promptName: "Māori", zh: "Te Reo Māori", en: "Māori"),
        MeetingTarget(code: "sm", promptName: "Samoan", zh: "Gagana Samoa", en: "Samoan"),
        MeetingTarget(code: "haw", promptName: "Hawaiian", zh: "ʻŌlelo Hawaiʻi", en: "Hawaiian"),
        MeetingTarget(code: "lb", promptName: "Luxembourgish", zh: "Lëtzebuergesch", en: "Luxembourgish"),
        MeetingTarget(code: "fy", promptName: "Frisian", zh: "Frysk", en: "Frisian"),
        MeetingTarget(code: "co", promptName: "Corsican", zh: "Corsu", en: "Corsican")
    ]

    static let all: [MeetingTarget] = common + more
}

// MARK: - 引擎（转写文本整理 / 翻译 / Word 文档）

enum MeetingEngine {
    enum Mode { case original, translation }

    static let audioExtensions: Set<String> = [
        "mp3", "m4a", "wav", "aac", "flac", "ogg", "opus", "aiff", "aif", "caf", "m4b", "wma", "amr"
    ]

    static func isAudioURL(_ url: URL) -> Bool {
        audioExtensions.contains(url.pathExtension.lowercased())
    }

    /// 把 Whisper 的分段结果合并成适合阅读的段落。
    static func paragraphs(from entries: [CutSubtitleEntry]) -> [String] {
        var paras: [String] = []
        var cur = ""
        var lastEnd = 0.0
        for e in entries {
            let text = e.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { continue }
            if !cur.isEmpty {
                let gap = e.start - lastEnd
                let tail = cur.last ?? " "
                let sentenceEnd = "。！？.!?…".contains(tail)
                if gap > 1.5 || cur.count > 260 || (gap > 0.8 && sentenceEnd && cur.count > 45) {
                    paras.append(cur)
                    cur = ""
                }
            }
            if cur.isEmpty {
                cur = text
            } else if containsCJK(cur) || containsCJK(text) {
                cur += text
            } else {
                cur += " " + text
            }
            lastEnd = e.end
        }
        if !cur.isEmpty { paras.append(cur) }
        return paras
    }

    static func plainText(from entries: [CutSubtitleEntry]) -> String {
        paragraphs(from: entries).joined(separator: "\n\n")
    }

    static func containsCJK(_ s: String) -> Bool {
        s.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) || (0x3040...0x30FF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value) }
    }

    /// 免费翻译接口按行调用：把长段落切成不超过 maxLen 的句子块，保留原始空格，便于原样拼回。
    static func chunkForFree(_ text: String, maxLen: Int = 360) -> (chunks: [String], paragraphs: [[Int]]) {
        let paras = text.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        var chunks: [String] = []
        var mapping: [[Int]] = []
        let stops: Set<Character> = ["。", "！", "？", ".", "!", "?", "；", ";", "…"]
        for p in paras {
            var idxs: [Int] = []
            var buf = ""
            let chars = Array(p)
            var i = 0
            while i < chars.count {
                let ch = chars[i]
                buf.append(ch)
                i += 1
                var flush = false
                if buf.count >= maxLen {
                    flush = true
                } else if stops.contains(ch) {
                    while i < chars.count, chars[i] == " " || chars[i] == "\t" {
                        buf.append(chars[i])
                        i += 1
                    }
                    flush = true
                }
                if flush {
                    idxs.append(chunks.count)
                    chunks.append(buf)
                    buf = ""
                }
            }
            if !buf.isEmpty {
                idxs.append(chunks.count)
                chunks.append(buf)
            }
            mapping.append(idxs)
        }
        return (chunks, mapping)
    }

    /// 翻译整段文字：优先大模型；失败自动回退 Google → MyMemory 免费接口。
    static func translate(text: String, target: MeetingTarget, llm: VideoCutEngine.CutLLMConfig?, job: SpeechJob? = nil, onProgress: ((Double) -> Void)? = nil) async -> Result<String, CutMessageError> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(CutMessageError(message: L("没有可翻译的文字"))) }
        guard !target.isNone else { return .failure(CutMessageError(message: L("请先选择要翻译成的语言"))) }
        var llmError = ""
        if let llm, llm.enabled, !llm.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let r = await VideoCutEngine.llmTranslateText(trimmed, targetLanguage: target.promptName, config: llm, job: job, onProgress: onProgress)
            switch r {
            case .success(let out) where !out.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty:
                return .success(out)
            case .success:
                llmError = L("大模型返回了空内容")
            case .failure(let err):
                if err.message == "已停止" || job?.cancelled == true { return .failure(err) }
                llmError = err.message
            }
            if job?.cancelled == true { return .failure(CutMessageError(message: "已停止")) }
        }
        let chunks = chunkForFree(trimmed)
        guard !chunks.chunks.isEmpty else { return .failure(CutMessageError(message: L("没有可翻译的文字"))) }
        let res = await VideoCutEngine.translateLines(chunks.chunks, target: target.code, job: job) { p in
            onProgress?(p)
        }
        switch res {
        case .success(let lines):
            guard lines.count == chunks.chunks.count else {
                return .failure(CutMessageError(message: L("翻译结果和原文段数对不上，已保留原文")))
            }
            let paras = chunks.paragraphs.map { idxs in
                idxs.map { lines[$0] }.joined()
            }
            return .success(paras.joined(separator: "\n\n"))
        case .failure(let err):
            if err.message == "已停止" || job?.cancelled == true { return .failure(err) }
            let detail = llmError.isEmpty ? err.message : LF("大模型失败（%@），免费翻译也失败：%@", llmError, err.message)
            return .failure(CutMessageError(message: detail))
        }
    }

    static func buildMarkdown(sourceName: String, languageName: String, transcript: String, translation: String, targetName: String) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: isEnglishUI ? "en_US_POSIX" : "zh_CN")
        df.dateFormat = isEnglishUI ? "yyyy-MM-dd HH:mm" : "yyyy年M月d日 HH:mm"
        let sep = isEnglishUI ? ": " : "："
        var md = "# \(L("会议纪要"))\n\n"
        md += "- \(L("生成时间"))\(sep)\(df.string(from: Date()))\n"
        if !sourceName.isEmpty { md += "- \(L("来源"))\(sep)\(sourceName)\n" }
        md += "- \(L("识别语言"))\(sep)\(languageName)\n"
        if !translation.isEmpty && !targetName.isEmpty {
            md += "- \(L("译文语言"))\(sep)\(targetName)\n"
        }
        md += "\n## \(L("转写原文"))\n\n\(transcript)\n"
        if !translation.isEmpty {
            md += "\n## \(L("译文"))（\(targetName)）\n\n\(translation)\n"
        }
        return md
    }

    static func docxData(sourceName: String, languageName: String, transcript: String, translation: String, targetName: String) throws -> Data {
        let md = buildMarkdown(sourceName: sourceName, languageName: languageName, transcript: transcript, translation: translation, targetName: targetName)
        return try MarkdownDocx.build(markdown: md, title: L("会议纪要"))
    }
}
