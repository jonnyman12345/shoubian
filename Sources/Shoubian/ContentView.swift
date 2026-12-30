import SwiftUI

struct ContentView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        routed(base).id(app.languageRev)
    }

    private var base: some View {
        HStack(spacing: 0) {
            SidebarView()
            Rectangle().fill(Theme.border).frame(width: 1)
            Group {
                switch app.tool {
                case .home:
                    HomeView()
                case .ofd:
                    OFDReaderView(store: app.ofd)
                case .images:
                    ImagesToPDFView(store: app.images)
                case .idphoto:
                    IDPhotoView(store: app.idphoto)
                case .parcel:
                    ParcelView(store: app.parcel)
                case .archive:
                    ArchiveView(store: app.archive)
                case .video:
                    VideoDownloadView(store: app.video)
                case .videoCut:
                    VideoCutView(store: app.videoCut)
                case .markdown:
                    MarkdownView(store: app.markdown)
                case .currency:
                    CurrencyView(store: app.currency)
                case .meeting:
                    MeetingView(store: app.meeting)
                case .systemInfo:
                    SystemInfoView(store: app.systemInfo)
                case .systemOptimize:
                    SystemOptimizeView(store: app.systemOptimize)
                case .calculator:
                    CalculatorView(store: app.calculator)
                case .calendar:
                    CalendarToolView(store: app.calendar)
                case .health:
                    HealthView(store: app.health)
                case .ebook:
                    ZlibView(store: app.ebook)
                case .pdfTools:
                    PDFToolsView(store: app.pdfTools)
                case .ocr:
                    OCRView(store: app.ocr)
                case .imageConvert:
                    ImageConvertView(store: app.imageConvert)
                case .colorPicker:
                    ColorPickerView(store: app.colorPicker)
                case .qrCode:
                    QRCodeView(store: app.qrCode)
                case .rename:
                    RenameView(store: app.rename)
                case .wifi:
                    WiFiView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
        }
        .frame(minWidth: 1040, minHeight: 680)
        .background(Color.white)
        .overlay(DropHighlight(isOn: app.dropHighlight))
        .onDrop(of: [.fileURL], isTargeted: $app.dropHighlight) { providers in
            app.handleDropProviders(providers)
        }
    }

    private func routed<V: View>(_ view: V) -> some View {
        pdfMergeRoutes(demoRoutes(filesRoutes(view)))
    }

    private func pdfMergeRoutes<V: View>(_ view: V) -> some View {
        view.onReceive(NotificationCenter.default.publisher(for: .shoubianPDFMergeDemo)) { note in
            app.tool = .pdfTools
            if let paths = note.object as? [String] {
                app.pdfTools.addMergeFiles(paths.map { URL(fileURLWithPath: $0) })
                app.pdfTools.tab = .merge
            }
        }
    }

    private func filesRoutes<V: View>(_ view: V) -> some View {
        view
            .onReceive(NotificationCenter.default.publisher(for: .shoubianOpenURLs)) { note in
                if let urls = note.object as? [URL] {
                    app.handleDroppedURLs(urls)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianOpenIDPhoto)) { note in
                if let urls = note.object as? [URL], let u = urls.first {
                    app.openIDPhoto(u)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianVideoURL)) { note in
                app.tool = .video
                app.video.urlText = (note.object as? String) ?? ""
                app.video.parse()
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianCutOpen)) { note in
                app.tool = .videoCut
                if let path = note.object as? String {
                    let u = URL(fileURLWithPath: path)
                    app.videoCut.add(urls: [u])
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianCutRun)) { note in
                app.tool = .videoCut
                if let path = note.object as? String {
                    let u = URL(fileURLWithPath: path)
                    app.videoCut.add(urls: [u])
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
                    app.videoCut.start()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianCutReviewRun)) { note in
                app.tool = .videoCut
                if let path = note.object as? String {
                    let u = URL(fileURLWithPath: path)
                    app.videoCut.add(urls: [u])
                }
                app.videoCut.selectModule(.review)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    app.videoCut.start()
                }
            }
    }

    private func demoRoutes<V: View>(_ view: V) -> some View {
        view
            .onReceive(NotificationCenter.default.publisher(for: .shoubianSelectTool)) { note in
                if let raw = note.object as? String, let t = Tool(rawValue: raw) { app.tool = t }
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianAbout)) { _ in
                app.showAbout = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianParcelDemo)) { _ in
                app.tool = .parcel
                app.parcel.loadDemo()
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianArchiveDemo)) { _ in
                app.tool = .archive
                app.archive.loadDemo()
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianArchiveDemoExtract)) { _ in
                app.tool = .archive
                app.archive.loadDemoExtract()
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianVideoDemo)) { _ in
                app.tool = .video
                app.video.loadDemo()
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianMarkdownDemo)) { _ in
                app.tool = .markdown
                app.markdown.loadSample()
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianZlibDemo)) { _ in
                app.tool = .ebook
                app.ebook.loadDemo()
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianHealthDemo)) { _ in
                app.tool = .health
                app.health.loadDemo()
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianCurrencyDemo)) { _ in
                app.tool = .currency
                app.currency.loadDemo()
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianCurrencyOpen)) { _ in
                app.tool = .currency
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianCutDemo)) { _ in
                app.tool = .videoCut
                app.videoCut.loadDemo()
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianMeetingDemo)) { _ in
                app.tool = .meeting
                app.meeting.loadDemo()
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianMeetingRecordingDemo)) { _ in
                app.tool = .meeting
                app.meeting.loadRecordingDemo()
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianMeetingOpen)) { note in
                guard let info = note.object as? [String: String], let path = info["path"] else { return }
                app.tool = .meeting
                if let lang = info["lang"], MeetingLanguage.all.contains(where: { $0.id == lang }) {
                    app.meeting.languageID = lang
                }
                if let t = info["target"], MeetingTarget.all.contains(where: { $0.id == t }) {
                    app.meeting.targetID = t
                }
                let u = URL(fileURLWithPath: path)
                app.meeting.load(url: u, autoTranscribe: info["run"] == "1")
                if info["translate"] == "1" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                        app.meeting.startTranslate()
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoubianCutModule)) { note in
                guard let info = note.object as? [String: String], let path = info["path"] else { return }
                app.tool = .videoCut
                app.videoCut.add(urls: [URL(fileURLWithPath: path)])
                if let name = info["module"], let m = CutModule(rawValue: name) {
                    app.videoCut.selectModule(m)
                }
                if let lname = info["lang"], let l = CutSpeechLanguage(rawValue: lname) {
                    app.videoCut.speechLanguage = l
                }
                if let tname = info["target"], let t = CutTranslateTarget(rawValue: tname) {
                    app.videoCut.translateTarget = t
                }
                if info["sample"] == "1" {
                    app.videoCut.subtitleSRT = """
                    1
                    00:00:00,400 --> 00:00:02,600
                    大家好，这里是手边视频快剪

                    2
                    00:00:03,400 --> 00:00:06,600
                    自动识别语音生成字幕，也可以导入 SRT

                    3
                    00:00:07,200 --> 00:00:10,200
                    改好之后一键烧录进画面
                    """
                }
                if info["sampleImage"] == "1", let img = VideoCutEngine.makeSampleWatermarkImage() {
                    app.videoCut.wmImage = img
                    app.videoCut.wmKind = .image
                }
                if info["run"] == "1" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                        app.videoCut.start()
                    }
                }
                if info["asr"] == "1" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                        app.videoCut.startTranscribe()
                    }
                }
                if let tname = info["translate"], let t = CutTranslateTarget(rawValue: tname) {
                    app.videoCut.translateTarget = t
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                        app.videoCut.startTranslate()
                    }
                }
            }
            .sheet(isPresented: $app.showAbout) {
                AboutView().environmentObject(app)
            }
            .sheet(isPresented: Binding(get: { app.update.promptVisible }, set: { app.update.promptVisible = $0 })) {
                UpdatePromptView().environmentObject(app)
            }
    }
}

struct DropHighlight: View {
    let isOn: Bool

    var body: some View {
        if isOn {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                .padding(6)
                .allowsHitTesting(false)
        }
    }
}
