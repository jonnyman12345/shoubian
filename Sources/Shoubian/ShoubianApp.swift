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
        if let i = args.firstIndex(of: "--parcel-query"), i + 1 < args.count {
            let code = MainActor.assumeIsolated { SelfTest.parcelQueryCLI(number: args[i + 1]) }
            exit(code)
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
    static let shoubianCurrencyDemo = Notification.Name("shoubian.currencyDemo")
    static let shoubianCurrencyOpen = Notification.Name("shoubian.currencyOpen")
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
