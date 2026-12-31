import SwiftUI
import AppKit

@main
struct ShoubianApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var app = AppState()

    var body: some Scene {
        Window("手边", id: "main") {
            ContentView()
                .environmentObject(app)
                .background(WindowConfigurator())
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1240, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) { }
            CommandGroup(replacing: .appInfo) {
                Button("关于手边") { app.showAbout = true }
                Button("检查更新…") { app.showAbout = true; app.update.check() }
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--selftest") {
            let code = MainActor.assumeIsolated { SelfTest.run() }
            exit(code)
        }
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--idphoto-preview"), i + 2 < args.count {
            let code = MainActor.assumeIsolated { SelfTest.idphotoPreview(input: args[i + 1], output: args[i + 2]) }
            exit(code)
        }
        if let i = args.firstIndex(of: "--idphoto"), i + 1 < args.count {
            let u = URL(fileURLWithPath: args[i + 1])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .shoubianOpenIDPhoto, object: [u])
            }
        }
        if let i = args.firstIndex(of: "--idphoto-sheet-preview"), i + 2 < args.count {
            let specID: String? = (i + 3 < args.count && !args[i + 3].hasPrefix("-")) ? args[i + 3] : nil
            let code = MainActor.assumeIsolated { SelfTest.idphotoSheetPreview(input: args[i + 1], output: args[i + 2], specID: specID) }
            exit(code)
        }
        if let i = args.firstIndex(of: "--idphoto-sheet"), i + 1 < args.count {
            let u = URL(fileURLWithPath: args[i + 1])
            let specID: String? = (i + 2 < args.count && !args[i + 2].hasPrefix("-")) ? args[i + 2] : nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .shoubianOpenIDPhoto, object: [u])
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                NotificationCenter.default.post(name: .shoubianIDPhotoSheet, object: specID)
            }
        }
        if let i = args.firstIndex(of: "--ocr-test"), i + 1 < args.count {
            exit(SelfTest.ocrCLI(path: args[i + 1]))
        }
        if let i = args.firstIndex(of: "--img-convert-test"), i + 3 < args.count {
            let maxEdge = (i + 4 < args.count ? Int(args[i + 4]) : nil) ?? 0
            let q = (i + 5 < args.count ? Double(args[i + 5]) : nil) ?? 0.82
            exit(MainActor.assumeIsolated { SelfTest.imageConvertCLI(input: args[i + 1], outDir: args[i + 2], fmt: args[i + 3], maxEdge: maxEdge, quality: q) })
        }
        if let i = args.firstIndex(of: "--qr-test"), i + 2 < args.count {
            exit(MainActor.assumeIsolated { SelfTest.qrCLI(text: args[i + 1], out: args[i + 2]) })
        }
        if let i = args.firstIndex(of: "--qr-scan-test"), i + 1 < args.count {
            exit(SelfTest.qrScanCLI(path: args[i + 1]))
        }
        if let i = args.firstIndex(of: "--pdf-translate-test"), i + 2 < args.count {
            exit(MainActor.assumeIsolated { SelfTest.pdfTranslateCLI(input: args[i + 1], target: args[i + 2]) })
        }
        if let demo = ProcessInfo.processInfo.environment["SHOUBIAN_PDF_MERGE_DEMO"], !demo.isEmpty {
            let paths = demo.split(separator: ":").map(String.init)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                NotificationCenter.default.post(name: .shoubianPDFMergeDemo, object: paths)
            }
        }
        if let i = args.firstIndex(of: "--pdf-merge-test"), i + 1 < args.count {
            exit(MainActor.assumeIsolated { SelfTest.pdfMergeCLI(input: args[i + 1]) })
        }
        if let i = args.firstIndex(of: "--pdf-tools-test"), i + 2 < args.count {
            exit(MainActor.assumeIsolated { SelfTest.pdfToolsCLI(input: args[i + 1], outDir: args[i + 2]) })
        }
        if let i = args.firstIndex(of: "--rename-test"), i + 1 < args.count {
            exit(MainActor.assumeIsolated { SelfTest.renameCLI(dir: args[i + 1]) })
        }
        if args.contains("--sysinfo-test") {
            exit(MainActor.assumeIsolated { SelfTest.sysinfoTestCLI() })
        }
        if let i = args.firstIndex(of: "--sysinfo-detail"), i + 1 < args.count {
            let raw = args[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                NotificationCenter.default.post(name: .shoubianSelectTool, object: "systemInfo")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                NotificationCenter.default.post(name: .shoubianSystemDetail, object: raw)
            }
        }
        if let i = args.firstIndex(of: "--zlib-test") {
            let q: String? = (i + 1 < args.count && !args[i + 1].hasPrefix("-")) ? args[i + 1] : nil
            exit(MainActor.assumeIsolated { SelfTest.zlibTestCLI(query: q) })
        }
        if args.contains("--optimize-test") {
            exit(MainActor.assumeIsolated { SelfTest.optimizeTestCLI() })
        }
        if args.contains("--optimize-quarantine-test") {
            exit(MainActor.assumeIsolated { SelfTest.optimizeQuarantineTestCLI() })
        }
        if args.contains("--calculator-test") {
            exit(MainActor.assumeIsolated { SelfTest.calculatorTestCLI() })
        }
        if args.contains("--calendar-test") {
            exit(MainActor.assumeIsolated { SelfTest.calendarTestCLI() })
        }
        if args.contains("--health-test") {
            exit(MainActor.assumeIsolated { SelfTest.healthTestCLI(imagePath: nil) })
        }
        if let i = args.firstIndex(of: "--health-test-image"), i + 1 < args.count {
            exit(MainActor.assumeIsolated { SelfTest.healthTestCLI(imagePath: args[i + 1]) })
        }
        if args.contains("--ebook-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                NotificationCenter.default.post(name: .shoubianZlibDemo, object: nil)
            }
        }
        if args.contains("--health-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .shoubianHealthDemo, object: nil)
            }
        }
        if let i = args.firstIndex(of: "--parcel-query"), i + 1 < args.count {
            let code = MainActor.assumeIsolated { SelfTest.parcelQueryCLI(number: args[i + 1]) }
            exit(code)
        }
        if args.contains("--update-test") {
            let sem = DispatchSemaphore(value: 0)
            var out = "ERR"
            Task.detached {
                do {
                    let info = try await UpdateEngine.fetchLatest(feed: UpdateEngine.feedURL)
                    out = "local=\(UpdateEngine.currentVersion) remote=\(info.version) asset=\(info.assetName) newer=\(UpdateEngine.isNewer(info.version, than: UpdateEngine.currentVersion))"
                } catch {
                    out = "ERR \(error)"
                }
                sem.signal()
            }
            sem.wait()
            print(out)
            exit(0)
        }
        if args.contains("--wifi-test") {
            let r = MainActor.assumeIsolated { WiFiEngine.diagnose() }
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let d = try? enc.encode(r), let s = String(data: d, encoding: .utf8) { print(s) }
            exit(0)
        }
        if args.contains("--parcel-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .shoubianParcelDemo, object: nil)
            }
        }
        if let i = args.firstIndex(of: "--video-test"), i + 1 < args.count {
            let outDir = (i + 2 < args.count && !args[i + 2].hasPrefix("-")) ? args[i + 2] : NSTemporaryDirectory() + "shoubian-video-test"
            let code = MainActor.assumeIsolated { SelfTest.videoTestCLI(url: args[i + 1], outDir: outDir) }
            exit(code)
        }
        if let i = args.firstIndex(of: "--tool"), i + 1 < args.count {
            let raw = args[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                NotificationCenter.default.post(name: .shoubianSelectTool, object: raw)
            }
        }
        if let i = args.firstIndex(of: "--open-file"), i + 1 < args.count {
            let u = URL(fileURLWithPath: args[i + 1])
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                NotificationCenter.default.post(name: .shoubianOpenURLs, object: [u])
            }
        }
        if args.contains("--about") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                NotificationCenter.default.post(name: .shoubianAbout, object: nil)
            }
        }
        if args.contains("--archive-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .shoubianArchiveDemo, object: nil)
            }
        }
        if args.contains("--archive-demo-extract") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .shoubianArchiveDemoExtract, object: nil)
            }
        }
        if args.contains("--video-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .shoubianVideoDemo, object: nil)
            }
        }
        if let i = args.firstIndex(of: "--video-url"), i + 1 < args.count {
            let u = args[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                NotificationCenter.default.post(name: .shoubianVideoURL, object: u)
            }
        }
        if let i = args.firstIndex(of: "--md-export"), i + 2 < args.count {
            let code = MainActor.assumeIsolated { SelfTest.mdExportCLI(input: args[i + 1], output: args[i + 2]) }
            exit(code)
        }
        if args.contains("--currency-test") {
            let code = MainActor.assumeIsolated { SelfTest.currencyTestCLI() }
            exit(code)
        }
        if args.contains("--currency-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .shoubianCurrencyDemo, object: nil)
            }
        }
        if args.contains("--currency-open") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                NotificationCenter.default.post(name: .shoubianCurrencyOpen, object: nil)
            }
        }
        if args.contains("--markdown-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .shoubianMarkdownDemo, object: nil)
            }
        }
        if args.contains("--meeting-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .shoubianMeetingDemo, object: nil)
            }
        }
        if args.contains("--meeting-llm-test") {
            exit(MainActor.assumeIsolated { SelfTest.meetingLLMTestCLI() })
        }
        if let i = args.firstIndex(of: "--meeting-live-test"), i + 1 < args.count {
            let secs = Double(args[i + 1]) ?? 10.0
            exit(MainActor.assumeIsolated { SelfTest.meetingLiveTestCLI(seconds: secs) })
        }
        if let i = args.firstIndex(of: "--meeting-record-test"), i + 1 < args.count {
            let secs = Double(args[i + 1]) ?? 3.0
            exit(MainActor.assumeIsolated { SelfTest.meetingRecordCLI(seconds: secs) })
        }
        if args.contains("--meeting-mic-status") {
            exit(MainActor.assumeIsolated { SelfTest.meetingMicStatusCLI() })
        }
        if args.contains("--meeting-recording-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .shoubianMeetingRecordingDemo, object: nil)
            }
        }
        if let i = args.firstIndex(of: "--meeting-open"), i + 1 < args.count {
            var info: [String: String] = ["path": args[i + 1]]
            if args.contains("--meeting-run") { info["run"] = "1" }
            if let li = args.firstIndex(of: "--meeting-lang"), li + 1 < args.count { info["lang"] = args[li + 1] }
            if let ti = args.firstIndex(of: "--meeting-target"), ti + 1 < args.count { info["target"] = args[ti + 1] }
            if args.contains("--meeting-translate-run") { info["translate"] = "1" }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                NotificationCenter.default.post(name: .shoubianMeetingOpen, object: info)
            }
        }
        if let i = args.firstIndex(of: "--meeting-transcribe"), i + 1 < args.count {
            let lang = (i + 2 < args.count && !args[i + 2].hasPrefix("-")) ? args[i + 2] : "auto"
            let out = (i + 3 < args.count && !args[i + 3].hasPrefix("-")) ? args[i + 3] : ""
            let code = MainActor.assumeIsolated { SelfTest.meetingTranscribeCLI(input: args[i + 1], languageCode: lang, output: out) }
            exit(code)
        }
        if let i = args.firstIndex(of: "--meeting-translate"), i + 3 < args.count {
            let mode = (i + 4 < args.count && !args[i + 4].hasPrefix("-")) ? args[i + 4] : "llm"
            let code = MainActor.assumeIsolated { SelfTest.meetingTranslateCLI(input: args[i + 1], output: args[i + 2], targetID: args[i + 3], mode: mode) }
            exit(code)
        }
        if let i = args.firstIndex(of: "--meeting-docx"), i + 1 < args.count {
            let out = (i + 2 < args.count && !args[i + 2].hasPrefix("-")) ? args[i + 2] : ""
            let trans = (i + 3 < args.count && !args[i + 3].hasPrefix("-")) ? args[i + 3] : ""
            let code = MainActor.assumeIsolated { SelfTest.meetingDocxCLI(input: args[i + 1], output: out, translationPath: trans) }
            exit(code)
        }
        if let i = args.firstIndex(of: "--cut-filter"), i + 2 < args.count {
            let mode = (i + 3 < args.count && !args[i + 3].hasPrefix("-")) ? args[i + 3] : "精炼"
            let code = SelfTest.cutFilterCLI(input: args[i + 1], output: args[i + 2], modeName: mode)
            exit(code)
        }
        if let i = args.firstIndex(of: "--cut-split"), i + 3 < args.count {
            let code = SelfTest.cutSplitCLI(input: args[i + 1], outDir: args[i + 2], spec: args[i + 3])
            exit(code)
        }
        if let i = args.firstIndex(of: "--cut-convert"), i + 3 < args.count {
            let code = SelfTest.cutConvertCLI(input: args[i + 1], output: args[i + 2], kind: args[i + 3])
            exit(code)
        }
        if let i = args.firstIndex(of: "--cut-review"), i + 1 < args.count {
            let code = SelfTest.cutReviewCLI(input: args[i + 1])
            exit(code)
        }
        if let i = args.firstIndex(of: "--cut-fix"), i + 2 < args.count {
            let code = SelfTest.cutFixCLI(input: args[i + 1], output: args[i + 2])
            exit(code)
        }
        if let i = args.firstIndex(of: "--cut-montage"), i + 2 < args.count {
            let order = (i + 3 < args.count && !args[i + 3].hasPrefix("-")) ? args[i + 3] : "sequence"
            let mute = args.contains("--mute")
            let outDir = (i + 4 < args.count && !args[i + 4].hasPrefix("-")) ? args[i + 4] : ""
            let code = SelfTest.cutMontageCLI(folder: args[i + 1], seconds: args[i + 2], order: order, mute: mute, outDir: outDir)
            exit(code)
        }
        if args.contains("--cut-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .shoubianCutDemo, object: nil)
            }
        }
        if let i = args.firstIndex(of: "--cut-review-run"), i + 1 < args.count {
            let u = args[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                NotificationCenter.default.post(name: .shoubianCutReviewRun, object: u)
            }
        }
        if let i = args.firstIndex(of: "--cut-module"), i + 2 < args.count {
            var info: [String: String] = ["module": args[i + 1], "path": args[i + 2]]
            if let li = args.firstIndex(of: "--cut-lang"), li + 1 < args.count {
                info["lang"] = args[li + 1]
            }
            if let tgi = args.firstIndex(of: "--cut-target"), tgi + 1 < args.count {
                info["target"] = args[tgi + 1]
            }
            if args.contains("--cut-auto-run") { info["run"] = "1" }
            if args.contains("--cut-asr-run") { info["asr"] = "1" }
            if args.contains("--cut-sample-srt") { info["sample"] = "1" }
            if args.contains("--cut-sample-image") { info["sampleImage"] = "1" }
            if let ti = args.firstIndex(of: "--cut-translate-run"), ti + 1 < args.count {
                info["translate"] = args[ti + 1]
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                NotificationCenter.default.post(name: .shoubianCutModule, object: info)
            }
        }
        if let i = args.firstIndex(of: "--cut-subtitle"), i + 3 < args.count {
            let size = (i + 4 < args.count && !args[i + 4].hasPrefix("-")) ? args[i + 4] : "中"
            let code = SelfTest.cutSubtitleCLI(input: args[i + 1], srt: args[i + 2], output: args[i + 3], sizeName: size)
            exit(code)
        }
        if let i = args.firstIndex(of: "--cut-watermark"), i + 3 < args.count {
            let pos = (i + 4 < args.count && !args[i + 4].hasPrefix("-")) ? args[i + 4] : "右下"
            let light = (i + 5 < args.count && !args[i + 5].hasPrefix("-")) ? args[i + 5] : "白"
            let code = SelfTest.cutWatermarkCLI(input: args[i + 1], output: args[i + 2], text: args[i + 3], position: pos, light: light == "白")
            exit(code)
        }
        if let i = args.firstIndex(of: "--cut-watermark-image"), i + 3 < args.count {
            let pos = (i + 4 < args.count && !args[i + 4].hasPrefix("-")) ? args[i + 4] : "右下"
            let code = SelfTest.cutWatermarkImageCLI(input: args[i + 1], image: args[i + 2], output: args[i + 3], position: pos)
            exit(code)
        }
        if let i = args.firstIndex(of: "--cut-asr"), i + 1 < args.count {
            let lang = (i + 2 < args.count && !args[i + 2].hasPrefix("-")) ? args[i + 2] : "中文"
            let code = SelfTest.cutASRCLI(input: args[i + 1], language: lang)
            exit(code)
        }
        if let i = args.firstIndex(of: "--update-test"), i + 1 < args.count {
            exit(SelfTest.updateInstallCLI(feed: args[i + 1]))
        }
        if args.contains("--update-latest") {
            exit(SelfTest.updateLatestCLI())
        }
        if args.contains("--whisper-install") {
            exit(SelfTest.whisperInstallCLI())
        }
        if let i = args.firstIndex(of: "--cut-llm"), i + 3 < args.count {
            let code = SelfTest.cutLLMCLI(input: args[i + 1], output: args[i + 2], targetName: args[i + 3])
            exit(code)
        }
        if let i = args.firstIndex(of: "--cut-translate"), i + 3 < args.count {
            let code = SelfTest.cutTranslateCLI(input: args[i + 1], output: args[i + 2], targetName: args[i + 3])
            exit(code)
        }
        if let i = args.firstIndex(of: "--cut-open"), i + 1 < args.count {
            let u = args[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                NotificationCenter.default.post(name: .shoubianCutOpen, object: u)
            }
        }
        if let i = args.firstIndex(of: "--cut-run"), i + 1 < args.count {
            let u = args[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                NotificationCenter.default.post(name: .shoubianCutRun, object: u)
            }
        }
        let fileArgs = CommandLine.arguments.dropFirst().filter {
            !$0.hasPrefix("-") && FileManager.default.fileExists(atPath: $0)
        }
        if !fileArgs.isEmpty {
            let urls = fileArgs.map { URL(fileURLWithPath: $0) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .shoubianOpenURLs, object: urls)
            }
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        NotificationCenter.default.post(name: .shoubianOpenURLs, object: urls)
    }
}

extension Notification.Name {
    static let shoubianOpenURLs = Notification.Name("shoubian.openURLs")
    static let shoubianOpenIDPhoto = Notification.Name("shoubian.openIDPhoto")
    static let shoubianParcelDemo = Notification.Name("shoubian.parcelDemo")
    static let shoubianIDPhotoSheet = Notification.Name("shoubian.idPhotoSheet")
    static let shoubianArchiveDemo = Notification.Name("shoubian.archiveDemo")
    static let shoubianArchiveDemoExtract = Notification.Name("shoubian.archiveDemoExtract")
    static let shoubianVideoDemo = Notification.Name("shoubian.videoDemo")
    static let shoubianVideoURL = Notification.Name("shoubian.videoURL")
    static let shoubianMarkdownDemo = Notification.Name("shoubian.markdownDemo")
    static let shoubianMeetingDemo = Notification.Name("shoubian.meetingDemo")
    static let shoubianMeetingRecordingDemo = Notification.Name("shoubian.meetingRecordingDemo")
    static let shoubianMeetingOpen = Notification.Name("shoubian.meetingOpen")
    static let shoubianAbout = Notification.Name("shoubian.about")
    static let shoubianSelectTool = Notification.Name("shoubian.selectTool")
    static let shoubianCurrencyDemo = Notification.Name("shoubian.currencyDemo")
    static let shoubianHealthDemo = Notification.Name("shoubian.healthDemo")
    static let shoubianZlibDemo = Notification.Name("shoubian.zlibDemo")
    static let shoubianPDFMergeDemo = Notification.Name("shoubian.pdfMergeDemo")
    static let shoubianSystemDetail = Notification.Name("shoubian.systemDetail")
    static let shoubianCurrencyOpen = Notification.Name("shoubian.currencyOpen")
    static let shoubianCutDemo = Notification.Name("shoubian.cutDemo")
    static let shoubianCutOpen = Notification.Name("shoubian.cutOpen")
    static let shoubianCutRun = Notification.Name("shoubian.cutRun")
    static let shoubianCutReviewRun = Notification.Name("shoubian.cutReviewRun")
    static let shoubianCutModule = Notification.Name("shoubian.cutModule")
}

struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async {
            guard let w = v.window else { return }
            w.isMovableByWindowBackground = true
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.backgroundColor = .white
            w.minSize = NSSize(width: 1040, height: 680)
            w.setFrameAutosaveName("ShoubianMainWindow")
        }
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) { }
}
