import Foundation
import AppKit
import PDFKit
import AVFoundation

enum SelfTest {
    /// CLI: --idphoto-preview <input image> <output jpg> — renders the ID-photo pipeline for visual checks.
    @MainActor
    static func idphotoPreview(input: String, output: String) -> Int32 {
        let store = IDPhotoStore()
        store.format = .jpg
        store.background = .blue
        store.spec = IDPhotoSpec.all[0]
        guard let cg = IDPhotoProcessor.loadCGImage(url: URL(fileURLWithPath: input), maxPixel: 2000) else {
            print("IDPHOTO FAIL load \(input)")
            return 1
        }
        store.sourceImage = cg
        let face = IDPhotoProcessor.detectFace(in: cg)
        store.faceBox = face
        store.cutoutImage = IDPhotoProcessor.makeCutout(of: cg)
        store.outputDir = URL(fileURLWithPath: (output as NSString).deletingLastPathComponent)
        store.outputName = (output as NSString).lastPathComponent
        try? FileManager.default.removeItem(atPath: output)
        print("IDPHOTO face=\(face == nil ? "none" : "detected") cutout=\(store.cutoutImage == nil ? "no" : "yes")")
        if store.export(), let u = store.lastOutput {
            print("IDPHOTO OK \(u.path)")
            return 0
        }
        print("IDPHOTO FAIL \(store.errorMessage ?? "export")")
        return 1
    }

    /// CLI: --idphoto-sheet-preview <input image> <output jpg> [specID] — 6-inch sheet preview (specID → auto layout).
    @MainActor
    static func idphotoSheetPreview(input: String, output: String, specID: String? = nil) -> Int32 {
        let s = IDPhotoStore()
        guard let cg = IDPhotoProcessor.loadCGImage(url: URL(fileURLWithPath: input), maxPixel: 2000) else {
            print("SHEET FAIL load \(input)")
            return 1
        }
        s.sourceImage = cg
        s.faceBox = IDPhotoProcessor.detectFace(in: cg)
        s.cutoutImage = IDPhotoProcessor.makeCutout(of: cg)
        s.background = .blue
        let layout: IDPhotoSheetLayout
        if let specID, let sp = IDPhotoSpec.all.first(where: { $0.id == specID }) {
            s.spec = sp
            layout = .autoCurrent
        } else {
            layout = .oneInch8
        }
        let dir = URL(fileURLWithPath: (output as NSString).deletingLastPathComponent)
        let name = (output as NSString).lastPathComponent
        try? FileManager.default.removeItem(atPath: output)
        if let u = s.exportSheet(layout: layout, cutLines: true, format: .jpg, dir: dir, baseName: name) {
            let p = layout.plan(for: s.spec)
            print("SHEET OK \(u.path) layout=\(p.spec.shortName) \(p.cols)x\(p.rows) count=\(p.count)")
            return 0
        }
        print("SHEET FAIL \(s.errorMessage ?? "export")")
        return 1
    }

    /// CLI: --video-test <url> [outdir] — parse + download a video end-to-end.
    @MainActor
    static func videoTestCLI(url: String, outDir: String) -> Int32 {
        let s = VideoDownloadStore()
        s.urlText = url
        s.proxyText = VideoEngine.systemProxy()
        s.useProxy = !s.proxyText.isEmpty
        s.outputDir = URL(fileURLWithPath: outDir, isDirectory: true)
        try? FileManager.default.createDirectory(at: s.outputDir, withIntermediateDirectories: true)
        s.quality = .p720
        s.revealAfter = false
        s.parse()
        let d1 = Date().addingTimeInterval(45)
        while Date() < d1 && s.isParsing { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        guard let info = s.info else {
            print("VIDEO FAIL parse \(s.errorMessage ?? "unknown")")
            return 1
        }
        print("VIDEO INFO \(info.title) | \(info.uploader) | \(info.durationText) | \(info.platformName)")
        s.download()
        let d2 = Date().addingTimeInterval(180)
        while Date() < d2 && s.isDownloading { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        if let u = s.lastOutputURL {
            let size = ((try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? NSNumber)?.int64Value) ?? 0
            print("VIDEO OK \(u.path) bytes=\(size)")
            return 0
        }
        print("VIDEO FAIL download \(s.errorMessage ?? "unknown")")
        return 1
    }

    /// CLI: --zlib-test [query] — verify bundled zlib binary, mirror doctor and optional logged-in search.
    @MainActor
    static func zlibTestCLI(query: String?) -> Int32 {
        guard let path = ZlibStore.binaryPath() else {
            print("ZLIB FAIL binary not found")
            return 1
        }
        print("ZLIB binary=\(path)")
        var done = false
        var code: Int32 = 1
        Task { @MainActor in
            let v = await ZlibStore.run(["version"], timeout: 30)
            let version = v.combined.trimmingCharacters(in: .whitespacesAndNewlines)
            print("ZLIB version status=\(v.status) \(version)")
            if v.status != 0 || !version.contains("v0.0.") {
                print("ZLIB FAIL version")
                done = true; code = 1; return
            }
            let doc = await ZlibStore.run(["doctor", "--json"], timeout: 60)
            var healthy = 0
            if let data = doc.out.data(using: .utf8),
               let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                healthy = arr.filter { ($0["status"] as? String) == "healthy" }.count
                print("ZLIB doctor domains=\(arr.count) healthy=\(healthy)")
            }
            if let q = query, !q.isEmpty {
                let res = await ZlibStore.run(["search", q, "--json", "--count", "3"], timeout: 90)
                if res.status == 0, let data = res.out.data(using: .utf8),
                   let decoded = try? JSONDecoder().decode(ZlibSearchResponse.self, from: data) {
                    print("ZLIB search query=\(q) books=\(decoded.books.count) total_pages=\(decoded.total_pages ?? 0)")
                    for b in decoded.books.prefix(3) {
                        print("ZLIB book \(b.id) | \(b.name) | \(b.authorsText) | \(b.year ?? "-") | \(b.extText) | \(b.size ?? "-")")
                    }
                    print("ZLIB OK")
                    done = true; code = 0; return
                }
                print("ZLIB search failed: \(ZlibStore.cleanError(res.combined))")
                done = true; code = 1; return
            }
            if healthy > 0 {
                print("ZLIB OK")
                done = true; code = 0
            } else {
                print("ZLIB FAIL no healthy domain (check network)")
                done = true; code = 1
            }
        }
        let start = Date()
        while !done && Date().timeIntervalSince(start) < 160 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        if !done { print("ZLIB FAIL timeout"); return 1 }
        return code
    }

    /// CLI: --sysinfo-test — print a live system snapshot for verification.
    @MainActor
    static func sysinfoTestCLI() -> Int32 {
        let store = SystemInfoStore()
        let deadline = Date().addingTimeInterval(4.2)
        while Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        let s = store.snapshot
        let cpu = s.cpuUsage.map { String(format: "%.1f%%", $0 * 100) } ?? "nil"
        let memPct = s.memoryTotal > 0 ? Double(s.memoryUsed) / Double(s.memoryTotal) * 100 : 0
        let net = s.network
        print("SYSINFO cpu=\(cpu) cores=\(s.coreCount) load=\(String(format: "%.2f", s.loadAverage.first ?? 0)) mem=\(SystemFormat.memory(s.memoryUsed))/\(SystemFormat.memory(s.memoryTotal)) (\(String(format: "%.1f", memPct))%) disk=\(SystemFormat.storage(s.diskTotal > s.diskFree ? s.diskTotal - s.diskFree : 0))/\(SystemFormat.storage(s.diskTotal)) battery=\(s.battery.map { SystemFormat.percent($0.level) } ?? "none") chip=\(s.chip) model=\(s.model) os=\(s.osVersion) uptime=\(SystemFormat.uptime(s.uptime)) net=\(net?.interfaceName ?? "none") ipv4=\(net?.ipv4 ?? "") router=\(net?.router ?? "") dns=\(net?.dns.joined(separator: ",") ?? "") mac=\(net?.mac ?? "") rxRate=\(String(format: "%.0f", net?.rxRate ?? 0)) txRate=\(String(format: "%.0f", net?.txRate ?? 0))")
        let gpu = s.gpu
        let gpuUsage = gpu?.usage.map { String(format: "%.0f%%", $0 * 100) } ?? "nil"
        print("SYSINFO EXTRA gpuUsage=\(gpuUsage) gpuName=\(gpu?.name ?? "") gpuCores=\(gpu?.coreCount ?? 0) gpuMem=\(gpu?.memoryUsed.map { SystemFormat.memory($0) } ?? "nil") diskRead=\(String(format: "%.0f", s.diskReadRate)) diskWrite=\(String(format: "%.0f", s.diskWriteRate)) pressure=\(s.memoryPressureLevel) thermal=\(SystemFormat.thermal(s.thermalState)) history=\(store.history.count) perCore=\(s.perCoreUsage.count)")
        let batteryExtra = s.battery.map { b in "health=\(b.health.map { String(format: "%.0f%%", $0 * 100) } ?? "nil") cycles=\(b.cycleCount.map(String.init) ?? "nil") temp=\(b.temperature.map { String(format: "%.1f", $0) } ?? "nil")" } ?? "none"
        print("SYSINFO BATTERY \(batteryExtra)")
        let w = store.wifiInfo
        print("SYSINFO WIFI phy=\(w?.phyMode ?? "nil") sec=\(w?.security ?? "nil") channel=\(w?.channel ?? "nil") signal=\(w?.signalDbm.map(String.init) ?? "nil") noise=\(w?.noiseDbm.map(String.init) ?? "nil") rate=\(w?.rateMbps.map { String(format: "%.0f", $0) } ?? "nil")")
        let di = store.diskInfo
        print("SYSINFO DISKINFO model=\(di?.mediaName ?? "nil") bus=\(di?.busProtocol ?? "nil") bsd=\(di?.deviceIdentifier ?? "nil") smart=\(di?.smartStatus ?? "nil") volumes=\(store.volumes.count) totalRead=\(SystemFormat.storage(s.diskTotalRead)) totalWrite=\(SystemFormat.storage(s.diskTotalWrite))")
        let sm = store.smartInfo
        print("SYSINFO SMART temp=\(sm?.temperatureC.map { String(format: "%.0f", $0) } ?? "nil") health=\(sm?.healthPercent.map { String(format: "%.0f", $0) } ?? "nil") read=\(sm?.totalReadTB.map { String(format: "%.2f", $0) } ?? "nil") written=\(sm?.totalWrittenTB.map { String(format: "%.2f", $0) } ?? "nil") cycles=\(sm?.powerCycles.map(String.init) ?? "nil") hours=\(sm?.powerOnHours.map(String.init) ?? "nil") unsafe=\(sm?.unsafeShutdowns.map(String.init) ?? "nil") media=\(sm?.mediaErrors.map(String.init) ?? "nil") spare=\(sm?.availableSpare.map { String(format: "%.0f", $0) } ?? "nil")")
        let hw = store.hardware
        print("SYSINFO HW freqAll=\(hw.cpuFreqAllMHz.map { String(format: "%.0f", $0) } ?? "nil") eff=\(hw.cpuFreqEffMHz.map { String(format: "%.0f", $0) } ?? "nil") perf=\(hw.cpuFreqPerfMHz.map { String(format: "%.0f", $0) } ?? "nil") cpuTemp=\(hw.cpuTempAvg.map { String(format: "%.1f", $0) } ?? "nil") gpuTemp=\(hw.gpuTempAvg.map { String(format: "%.1f", $0) } ?? "nil") fan=\(hw.fanRPM.map(String.init) ?? "nil") aneW=\(hw.anePowerW.map { String(format: "%.2f", $0) } ?? "nil")")
        print("SYSINFO PROCS cpu=\(store.topCPUProcesses.count) mem=\(store.topMemoryProcesses.count) net=\(store.topNetworkProcesses.count) disk=\(store.topDiskProcesses.count) topCPU=\(store.topCPUProcesses.first?.name ?? "-") \(String(format: "%.1f", store.topCPUProcesses.first?.cpu ?? 0))% topMEM=\(store.topMemoryProcesses.first?.name ?? "-") \(store.topMemoryProcesses.first.map { SystemFormat.memory($0.memory) } ?? "-") latency=\(store.latencyMs.map { String(format: "%.0f", $0) } ?? "nil") jitter=\(store.jitterMs.map { String(format: "%.0f", $0) } ?? "nil") cpuParts=\(String(format: "%.0f/%.0f/%.0f", s.cpuSystem * 100, s.cpuUser * 100, s.cpuIdle * 100)) memApp=\(SystemFormat.memory(s.memoryApp)) memWired=\(SystemFormat.memory(s.memoryWired)) memComp=\(SystemFormat.memory(s.memoryCompressed))")
        let ok = s.memoryTotal > 0 && s.diskTotal > 0 && s.coreCount > 0 && !s.chip.isEmpty && !s.osVersion.isEmpty && (net?.isConnected == true) && !(net?.ipv4.isEmpty ?? true) && gpu != nil && s.perCoreUsage.count == s.coreCount && store.history.count >= 1
        print("SYSINFO \(ok ? "OK" : "FAIL")")
        return ok ? 0 : 1
    }

    /// CLI: --optimize-quarantine-test — verify quarantine move, index, restore and protected-path refusal.
    @MainActor
    static func optimizeQuarantineTestCLI() -> Int32 {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let testDir = home.appendingPathComponent("Library/Caches/Shoubian-QA-QuarantineTest")
        try? fm.removeItem(at: testDir)
        try? fm.createDirectory(at: testDir, withIntermediateDirectories: true)
        let payload = testDir.appendingPathComponent("dummy.bin")
        try? Data(repeating: 1, count: 8192).write(to: payload)
        let item = OptimizeItem(title: "QA隔离测试", detail: "", path: testDir.path, size: 8192,
                                safety: .safe, category: "应用缓存", command: "", action: .remove)
        let result = SystemOptimizeStore.quarantineItems([item], retentionHours: 1)
        let store = SystemOptimizeStore()
        let q = store.quarantine.first(where: { $0.originalPath == testDir.path })
        let moved = q != nil && !fm.fileExists(atPath: testDir.path)
        if let q { store.restore(q) }
        let restored = fm.fileExists(atPath: testDir.path)
        try? fm.removeItem(at: testDir)
        let prot = OptimizeItem(title: "受保护系统缓存", detail: "", path: "/System/Library/Caches", size: 1,
                                safety: .safe, category: "应用缓存", command: "", action: .remove)
        let protResult = SystemOptimizeStore.quarantineItems([prot], retentionHours: 1)
        let ok = result.quarantinedCount == 1 && moved && restored && store.quarantine.isEmpty && protResult.quarantinedCount == 0 && !protResult.errors.isEmpty
        print("QUARANTINE count=\(result.quarantinedCount) moved=\(moved) restored=\(restored) list=\(store.quarantine.count) protectedBlocked=\(protResult.quarantinedCount == 0) errors=\(result.errors.count)")
        print("QUARANTINE \(ok ? "OK" : "FAIL")")
        return ok ? 0 : 1
    }

    /// CLI: --optimize-test — scan System Data categories without deleting anything.
    @MainActor
    static func optimizeTestCLI() -> Int32 {
        let items = SystemOptimizeStore.scanAll()
        let safe = items.filter { $0.safety == .safe }
        let review = items.filter { $0.safety == .review }
        let manual = items.filter { $0.safety == .manual }
        func total(_ a: [OptimizeItem]) -> Int64 { a.reduce(0) { $0 + $1.size } }
        print("OPTIMIZE items=\(items.count) total=\(SystemFormat.storage(UInt64(max(0, total(items))))) safe=\(safe.count)/\(SystemFormat.storage(UInt64(max(0, total(safe))))) review=\(review.count)/\(SystemFormat.storage(UInt64(max(0, total(review))))) manual=\(manual.count)")
        for item in items.sorted(by: { $0.size > $1.size }).prefix(8) {
            print("OPTIMIZE ITEM \(item.safety.rawValue) \(SystemFormat.storage(UInt64(max(0, item.size)))) \(item.title) | \(item.displayPath) | \(item.command)")
        }
        let ok = !items.isEmpty && !safe.isEmpty && items.allSatisfy { $0.action == .manual ? !$0.command.isEmpty : $0.command.isEmpty } && !items.contains { SystemOptimizeStore.isProtectedPath($0.path) }
        print("OPTIMIZE \(ok ? "OK" : "FAIL")")
        return ok ? 0 : 1
    }

    /// CLI: --calculator-test — verify expression evaluation and store input handling.
    @MainActor
    static func calculatorTestCLI() -> Int32 {
        let cases: [(String, Double?)] = [
            ("1+2×3", 7),
            ("(1+2)×3", 9),
            ("8÷2", 4),
            ("50%", 0.5),
            ("1÷0", nil),
            ("−3+5", 2),
            ("0.1+0.2", 0.3)
        ]
        var ok = true
        for (expr, expected) in cases {
            let v = CalculatorEngine.evaluate(expr)
            let pass: Bool
            if let expected, let v { pass = abs(v - expected) < 1e-9 } else { pass = (v == nil && expected == nil) }
            print("CALC \(expr) = \(v.map { CalculatorEngine.format($0) } ?? "nil") \(pass ? "OK" : "FAIL")")
            if !pass { ok = false }
        }
        let store = CalculatorStore()
        store.tap("7"); store.tap("×"); store.tap("8"); store.tap("=")
        let storePass = store.input == "56" && store.history.first?.result == "56"
        print("CALC store input=\(store.input) history=\(store.history.count) \(storePass ? "OK" : "FAIL")")
        ok = ok && storePass
        print("CALCULATOR \(ok ? "OK" : "FAIL")")
        return ok ? 0 : 1
    }

    /// CLI: --health-test / --health-test-image — verify medical model config, chat and report attachment flow.
    @MainActor
    static func healthTestCLI(imagePath: String?) -> Int32 {
        let store = HealthStore()
        var attachment: HealthAttachment?
        var question = "请用一句话回答：感冒时应该多喝水吗？"
        if let imagePath {
            let url = URL(fileURLWithPath: imagePath)
            switch HealthAttachment.prepare(url: url) {
            case .success(let att):
                attachment = att
                question = "请用一句话说明这张图片/报告上的主要内容。"
                print("HEALTH ATTACH kind=\(att.kind.rawValue) images=\(att.images.count) text=\(att.text.count) info=\(att.pageInfo)")
            case .failure(let err):
                print("HEALTH ATTACH FAIL \(err.message)")
                return 1
            }
        }
        let msgs = store.makeTestMessages(question: question, attachments: attachment.map { [$0] } ?? [])
        let cfg = store.config
        var done = false
        var code: Int32 = 1
        let started = Date()
        Task { @MainActor in
            var chunks = 0
            var firstMs: Int?
            var accumulated = ""
            let result = await HealthEngine.stream(messages: msgs, config: cfg) { piece in
                chunks += 1
                if firstMs == nil { firstMs = Int(Date().timeIntervalSince(started) * 1000) }
                accumulated += piece
            }
            let totalMs = Int(Date().timeIntervalSince(started) * 1000)
            switch result {
            case .success(let reply):
                let clean = reply.content.replacingOccurrences(of: "\n", with: " ")
                let preview = clean.count > 160 ? String(clean.prefix(160)) + "…" : clean
                print("HEALTH STREAM chunks=\(chunks) first=\(firstMs ?? -1)ms total=\(totalMs)ms chars=\(reply.content.count) finish=\(reply.finishReason ?? "-")")
                print("HEALTH REPLY chars=\(reply.content.count) finish=\(reply.finishReason ?? "-") preview=\(preview)")
                print("HEALTH OK")
                code = 0
            case .failure(let err):
                print("HEALTH FAIL \(err.message)")
                code = 1
            }
            done = true
        }
        let start = Date()
        while !done && Date().timeIntervalSince(start) < 240 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        if !done { print("HEALTH FAIL timeout"); return 1 }
        return code
    }

    /// CLI: --calendar-test — verify month grid, today selection and lunar/festival data.
    @MainActor
    static func calendarTestCLI() -> Int32 {
        let store = CalendarStore()
        let cells = store.days()
        let today = Date()
        let hasToday = cells.contains { Calendar(identifier: .gregorian).isDate($0.date, inSameDayAs: today) }
        let curCount = cells.filter { $0.isInMonth }.count
        let expected = Calendar(identifier: .gregorian).range(of: .day, in: .month, for: today)?.count ?? 0
        let title = store.monthTitle(store.displayedMonth)
        let lunar = store.lunarDescription(today)
        let ok = hasToday && curCount == expected && !title.isEmpty && !lunar.isEmpty
        print("CALENDAR title=\(title) cells=\(cells.count) daysInMonth=\(curCount) today=\(hasToday) lunar=\(lunar) \(ok ? "OK" : "FAIL")")
        return ok ? 0 : 1
    }

    static func ocrCLI(path: String) -> Int32 {
        switch OCRStore.recognizeFile(path) {
        case .success(let text):
            print("OCR OK chars=\(text.count) text=\(text.prefix(60).replacingOccurrences(of: "\n", with: " / "))")
            return text.isEmpty ? 1 : 0
        case .failure(let e):
            print("OCR FAIL \(e.localizedDescription)")
            return 1
        }
    }

    @MainActor
    static func imageConvertCLI(input: String, outDir: String, fmt: String, maxEdge: Int, quality: Double) -> Int32 {
        guard let format = ImageOutputFormat(rawValue: fmt) else {
            print("IMGCONV FAIL unknown format \(fmt)")
            return 1
        }
        let dir = URL(fileURLWithPath: outDir, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let res = ImageConvertStore.convertOne(url: URL(fileURLWithPath: input), format: format, quality: quality, maxEdge: maxEdge, outDir: dir)
        switch res {
        case .success(let o):
            print("IMGCONV OK \(o.url.path) \(o.width)x\(o.height) bytes=\(o.bytes)")
            return 0
        case .failure(let e):
            print("IMGCONV FAIL \(e.message)")
            return 1
        }
    }

    @MainActor
    static func qrCLI(text: String, out: String) -> Int32 {
        let store = QRCodeStore()
        store.text = text
        store.pixelSize = 512
        store.generate()
        guard let img = store.image, let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            print("QR FAIL generate")
            return 1
        }
        let rep = NSBitmapImageRep(cgImage: cg)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            print("QR FAIL png")
            return 1
        }
        do {
            try data.write(to: URL(fileURLWithPath: out))
            print("QR OK \(out) \(cg.width)x\(cg.height) bytes=\(data.count)")
            return 0
        } catch {
            print("QR FAIL write \(error)")
            return 1
        }
    }

    static func qrScanCLI(path: String) -> Int32 {
        switch QRCodeStore.scanFile(path) {
        case .success(let s):
            print("QRSCAN OK \(s)")
            return 0
        case .failure(let e):
            print("QRSCAN FAIL \(e.message)")
            return 1
        }
    }

    @MainActor
    static func pdfTranslateCLI(input: String, target: String) -> Int32 {
        let store = PDFToolsStore()
        store.open(URL(fileURLWithPath: input))
        guard store.document != nil else {
            print("PDFTRANSLATE FAIL open \(store.errorMessage ?? "")")
            return 1
        }
        store.targetID = target
        store.startTranslate()
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline && store.isWorking {
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        }
        if store.isWorking {
            print("PDFTRANSLATE FAIL timeout")
            return 1
        }
        guard let out = store.lastOutput, let doc = PDFDocument(url: out) else {
            print("PDFTRANSLATE FAIL \(store.errorMessage ?? "no output")")
            return 1
        }
                print("PDFTRANSLATE OK pages=\(doc.pageCount) path=\(out.path) preview=\(store.translatedText.prefix(60).replacingOccurrences(of: "\n", with: " / "))")
        return store.translatedText.isEmpty ? 1 : 0
    }

    @MainActor
    static func pdfToolsCLI(input: String, outDir: String) -> Int32 {
        let store = PDFToolsStore()
        store.open(URL(fileURLWithPath: input))
        guard store.document != nil else {
            print("PDFTOOLS FAIL open \(store.errorMessage ?? "")")
            return 1
        }
        let before = store.pageCount
        print("PDFTOOLS open pages=\(before) textChars=\(store.sourceText.count)")
        store.rotatePage(0)
        if before >= 2 { store.movePage(0, by: 1) }
        store.exportWord()
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline && store.isWorking {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        let word = store.lastOutput
        print("PDFTOOLS wordMode=\(store.layoutEngineReady ? "layout" : "text") err=\(store.errorMessage ?? "none")")
        store.exportEdited(selectedOnly: false)
        let pdf = store.lastOutput
        let ok = word != nil && pdf != nil && (word?.pathExtension == "docx") && (pdf?.pathExtension == "pdf")
        print("PDFTOOLS \(ok ? "OK" : "FAIL") word=\(word?.path ?? "nil") pdf=\(pdf?.path ?? "nil")")
        return ok ? 0 : 1
    }

    @MainActor
    static func pdfMergeCLI(input: String) -> Int32 {
        let url = URL(fileURLWithPath: input)
        guard let src = PDFDocument(url: url), !src.isLocked else {
            print("PDFMERGE FAIL cannot read \(input)")
            return 1
        }
        let srcPages = src.pageCount
        let store = PDFToolsStore()
        store.addMergeFiles([url, url])
        guard store.mergeItems.count == 2 else {
            print("PDFMERGE FAIL add items=\(store.mergeItems.count) err=\(store.errorMessage ?? "")")
            return 1
        }
        // Reorder then restore, verifying the list order controls merge order without changing the total.
        let firstID = store.mergeItems[0].id
        store.moveMergeItem(store.mergeItems[1].id, by: -1)
        let reordered = store.mergeItems[0].id != firstID
        store.moveMergeItem(store.mergeItems[0].id, by: 1)
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-pdf-merge-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        store.mergeOutputName = "merge-test"
        store.mergePDFs(to: tmp)
        guard let out = store.lastOutput, let doc = PDFDocument(url: out) else {
            print("PDFMERGE FAIL no output err=\(store.errorMessage ?? "")")
            try? FileManager.default.removeItem(at: tmp)
            return 1
        }
        let ok = doc.pageCount == srcPages * 2 && reordered
        print("PDFMERGE items=2 sourcePages=\(srcPages) outPages=\(doc.pageCount) reordered=\(reordered) \(ok ? "OK" : "FAIL") path=\(out.path)")
        try? FileManager.default.removeItem(at: tmp)
        return ok ? 0 : 1
    }

    @MainActor
    static func renameCLI(dir: String) -> Int32 {
        let store = RenameStore()
        store.add(urls: [URL(fileURLWithPath: dir, isDirectory: true)])
        store.prefix = "test"
        store.separator = "_"
        store.useSequence = true
        store.seqStart = 1
        store.seqDigits = 2
        store.findText = "a"
        store.replaceText = "A"
        let previews = store.items.map { "\($0.oldName)->\($0.newName)" }.joined(separator: ", ")
        print("RENAME preview \(previews) conflicts=\(store.conflictCount)")
        guard store.canExecute else {
            print("RENAME FAIL cannot execute")
            return 1
        }
        store.execute()
        let renamed = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
        print("RENAME after \(renamed.sorted())")
        store.undoLast()
        let restored = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
        let ok = renamed.contains(where: { $0.hasPrefix("test_") }) && restored.contains(where: { $0.hasPrefix("a") || $0.hasPrefix("file") })
        print("RENAME \(ok ? "OK" : "FAIL") restored=\(restored.sorted())")
        return ok ? 0 : 1
    }

    /// CLI: --parcel-query <number> — live tracking lookup for verification.
    @MainActor
    static func parcelQueryCLI(number: String) -> Int32 {
        let store = ParcelStore()
        store.query(number)
        let deadline = Date().addingTimeInterval(40)
        while Date() < deadline && store.isQuerying {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        if let r = store.result {
            print("PARCEL OK \(r.carrierName) \(r.number) state=\(r.state) status=\(r.statusText) events=\(r.events.count)")
            if let e = r.events.first {
                print("PARCEL latest \(e.time) \(e.context)")
            }
            return 0
        }
        print("PARCEL FAIL \(store.errorMessage ?? "unknown")")
        return 1
    }

    /// CLI: --md-export <input.md> <output.pdf|output.docx>
    @MainActor
    static func mdExportCLI(input: String, output: String) -> Int32 {
        let store = MarkdownStore()
        store.open(URL(fileURLWithPath: input))
        if let err = store.errorMessage {
            print("MD EXPORT FAIL open \(err)")
            return 1
        }
        let out = URL(fileURLWithPath: output)
        let ext = out.pathExtension.lowercased()
        do {
            if ext == "docx" {
                let data = try MarkdownDocx.build(markdown: store.text, title: store.displayName)
                try data.write(to: out, options: .atomic)
                print("MD EXPORT docx bytes=\(data.count) path=\(out.path)")
                return 0
            } else if ext == "pdf" {
                if let data = MarkdownPDFRenderer.render(markdown: store.text, title: store.displayName),
                   !data.isEmpty,
                   (try? data.write(to: out, options: .atomic)) != nil,
                   let doc = PDFDocument(url: out) {
                    let b = doc.page(at: 0)?.bounds(for: .mediaBox) ?? .zero
                    print("MD EXPORT pdf pages=\(doc.pageCount) size=\(Int(b.width))x\(Int(b.height)) path=\(out.path)")
                    return doc.pageCount > 0 ? 0 : 1
                }
                print("MD EXPORT FAIL pdf")
                return 1
            } else {
                print("MD EXPORT FAIL unsupported extension \(ext)")
                return 1
            }
        } catch {
            print("MD EXPORT FAIL \(error.localizedDescription)")
            return 1
        }
    }

    // MARK: Video quick-cut CLI

    static func cutFilterCLI(input: String, output: String, modeName: String = "精炼") -> Int32 {
        let url = URL(fileURLWithPath: input)
        guard let info = VideoCutEngine.probe(url) else { print("CUT FILTER FAIL probe"); return 1 }
        let mode = CutFilterMode.allCases.first { $0.rawValue == modeName } ?? .refined
        let all = VideoCutEngine.analyzeAllModes(url: url, duration: info.duration)
        guard let a = all[mode] else { print("CUT FILTER FAIL analyze"); return 1 }
        print("CUT ANALYZE duration=\(String(format: "%.2f", a.duration)) speech=\(String(format: "%.1f", a.speechDb)) blank=\(String(format: "%.1f", a.blankDb)) kept=\(String(format: "%.2f", a.keptDuration)) segments=\(a.segments.count) canCut=\(a.canCut) note=\(a.note)")
        guard a.canCut else { return 1 }
        let out = URL(fileURLWithPath: output)
        try? FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        let r = VideoCutEngine.runFilter(url: url, mode: mode, analysis: a, outURL: out, hasAudio: info.hasAudio, token: nil)
        if !r.ok { print("CUT FILTER FAIL \(VideoCutEngine.shortError(r.log))"); return 1 }
        let size = (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int64) ?? 0
        let outInfo = VideoCutEngine.probe(out)
        print("CUT FILTER OK mode=\(mode.rawValue) in=\(String(format: "%.2f", a.duration)) out=\(String(format: "%.2f", outInfo?.duration ?? 0)) segments=\(a.segments.count) bytes=\(size) path=\(out.path)")
        return 0
    }

    static func cutSplitCLI(input: String, outDir: String, spec: String) -> Int32 {
        let url = URL(fileURLWithPath: input)
        guard let info = VideoCutEngine.probe(url), info.duration > 0 else { print("CUT SPLIT FAIL probe"); return 1 }
        let dir = URL(fileURLWithPath: outDir)
        let segs: [CutSegment]
        if spec.lowercased() == "shot" {
            let shots = VideoCutEngine.detectShotTimes(url: url)
            segs = VideoCutEngine.splitSegments(duration: info.duration, mode: .byShot, seconds: 0, shots: shots)
            if segs.count <= 1 { print("CUT SPLIT FAIL no shot cuts shots=\(shots.count)"); return 1 }
        } else {
            let sec = Double(spec) ?? 30
            segs = VideoCutEngine.splitSegments(duration: info.duration, mode: .byDuration, seconds: sec, shots: [])
        }
        let r = VideoCutEngine.runSplit(url: url, segments: segs, outDir: dir, prefix: VideoCutEngine.baseName(url), hasAudio: info.hasAudio, token: nil)
        if let e = r.error { print("CUT SPLIT FAIL \(e)"); return 1 }
        print("CUT SPLIT OK spec=\(spec) segments=\(r.urls.count) dir=\(dir.path)")
        for u in r.urls {
            print("  \(u.lastPathComponent) duration=\(String(format: "%.2f", VideoCutEngine.probe(u)?.duration ?? 0))")
        }
        return 0
    }

    static func cutConvertCLI(input: String, output: String, kind: String) -> Int32 {
        let url = URL(fileURLWithPath: input)
        guard let info = VideoCutEngine.probe(url) else { print("CUT CONVERT FAIL probe"); return 1 }
        let t = CutConvertTarget.allCases.first { $0.ext == kind.lowercased() } ?? .mp4
        let out = URL(fileURLWithPath: output)
        try? FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        let r = VideoCutEngine.runConvert(url: url, target: t, outURL: out, duration: info.duration, hasAudio: info.hasAudio, token: nil)
        if !r.ok { print("CUT CONVERT FAIL \(VideoCutEngine.shortError(r.log))"); return 1 }
        let size = (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int64) ?? 0
        print("CUT CONVERT OK target=\(t.rawValue) bytes=\(size) path=\(out.path)")
        return 0
    }

    static func cutMontageCLI(folder: String, seconds: String, order: String, mute: Bool, outDir: String) -> Int32 {
        let dir = URL(fileURLWithPath: folder)
        guard let target = Double(seconds), target >= 1 else { print("CUT MONTAGE FAIL seconds"); return 1 }
        if !outDir.isEmpty {
            try? FileManager.default.createDirectory(at: URL(fileURLWithPath: outDir), withIntermediateDirectories: true)
        }
        let r = VideoCutEngine.runMontage(folder: dir, target: target, random: order.lowercased() == "random", mute: mute, token: nil)
        if let u = r.url {
            let info = VideoCutEngine.probe(u)
            print("CUT MONTAGE OK out=\(String(format: "%.2f", info?.duration ?? 0)) size=\(info?.width ?? 0)x\(info?.height ?? 0) audio=\(info?.hasAudio ?? false) path=\(u.path)")
            if !outDir.isEmpty {
                let dst = VideoCutEngine.uniqueURL(URL(fileURLWithPath: outDir), u.lastPathComponent)
                try? FileManager.default.moveItem(at: u, to: dst)
                print("CUT MONTAGE MOVED \(dst.path)")
            }
            return 0
        }
        print("CUT MONTAGE FAIL \(r.error ?? "cancelled")")
        return 1
    }

    static func cutFixCLI(input: String, output: String) -> Int32 {
        let url = URL(fileURLWithPath: input)
        let review = VideoCutEngine.review(url: url)
        let out = URL(fileURLWithPath: output)
        try? FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        let r = VideoCutEngine.runFixVolume(url: url, outURL: out, duration: review.duration, target: -16, token: nil)
        if !r.ok { print("CUT FIX FAIL \(VideoCutEngine.shortError(r.log))"); return 1 }
        let after = VideoCutEngine.review(url: out)
        print("CUT FIX OK before=\(review.loudness.map { String(format: "%.1f", $0) } ?? "-") after=\(after.loudness.map { String(format: "%.1f", $0) } ?? "-") path=\(out.path)")
        return after.loudness != nil && abs((after.loudness ?? 0) + 16) < 3 ? 0 : 1
    }

    static func cutSubtitleCLI(input: String, srt: String, output: String, sizeName: String) -> Int32 {
        let url = URL(fileURLWithPath: input)
        guard let info = VideoCutEngine.probe(url), info.hasVideo else { print("CUT SUBTITLE FAIL probe"); return 1 }
        guard let text = try? String(contentsOf: URL(fileURLWithPath: srt), encoding: .utf8) else { print("CUT SUBTITLE FAIL read srt"); return 1 }
        let entries = VideoCutEngine.parseSRT(text)
        guard !entries.isEmpty else { print("CUT SUBTITLE FAIL empty srt"); return 1 }
        let size = CutSubtitleSize.allCases.first { $0.rawValue == sizeName } ?? .medium
        let out = URL(fileURLWithPath: output)
        try? FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        let r = VideoCutEngine.runBurnSubtitle(url: url, outURL: out, entries: entries, size: size, info: info, token: nil)
        if !r.ok { print("CUT SUBTITLE FAIL \(VideoCutEngine.shortError(r.log))"); return 1 }
        let bytes = (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int64) ?? 0
        print("CUT SUBTITLE OK entries=\(entries.count) size=\(size.rawValue) bytes=\(bytes) path=\(out.path)")
        return 0
    }

    static func cutWatermarkCLI(input: String, output: String, text: String, position: String, light: Bool) -> Int32 {
        let url = URL(fileURLWithPath: input)
        guard let info = VideoCutEngine.probe(url), info.hasVideo else { print("CUT WM FAIL probe"); return 1 }
        var cfg = CutWatermarkConfig()
        cfg.kind = .text
        cfg.text = text
        cfg.lightText = light
        cfg.position = CutWatermarkPosition.allCases.first { $0.rawValue == position } ?? .bottomRight
        let out = URL(fileURLWithPath: output)
        try? FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        let r = VideoCutEngine.runWatermark(url: url, outURL: out, config: cfg, info: info, token: nil)
        if !r.ok {
            print("CUT WM FAIL \(VideoCutEngine.shortError(r.log))")
            print("CUT WM LOG \(r.log.suffix(700))")
            return 1
        }
        let bytes = (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int64) ?? 0
        print("CUT WM OK text=\(text) pos=\(cfg.position.rawValue) color=\(light ? "白" : "黑") bytes=\(bytes) path=\(out.path)")
        return 0
    }

    static func cutWatermarkImageCLI(input: String, image: String, output: String, position: String) -> Int32 {
        let url = URL(fileURLWithPath: input)
        guard let info = VideoCutEngine.probe(url), info.hasVideo else { print("CUT WM IMG FAIL probe"); return 1 }
        var cfg = CutWatermarkConfig()
        cfg.kind = .image
        cfg.imageURL = URL(fileURLWithPath: image)
        cfg.position = CutWatermarkPosition.allCases.first { $0.rawValue == position } ?? .bottomRight
        cfg.imageScale = 0.2
        cfg.opacity = 0.85
        let out = URL(fileURLWithPath: output)
        try? FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        let r = VideoCutEngine.runWatermark(url: url, outURL: out, config: cfg, info: info, token: nil)
        if !r.ok { print("CUT WM IMG FAIL \(VideoCutEngine.shortError(r.log))"); return 1 }
        let bytes = (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int64) ?? 0
        print("CUT WM IMG OK image=\(URL(fileURLWithPath: image).lastPathComponent) pos=\(cfg.position.rawValue) bytes=\(bytes) path=\(out.path)")
        return 0
    }

    static func cutASRCLI(input: String, language: String) -> Int32 {
        let url = URL(fileURLWithPath: input)
        guard let info = VideoCutEngine.probe(url) else { print("CUT ASR FAIL probe"); return 1 }
        guard let lang = CutSpeechLanguage.allCases.first(where: { $0.rawValue == language }) else {
            print("CUT ASR FAIL lang=\(language)")
            return 1
        }
        let sem = DispatchSemaphore(value: 0)
        final class Box { var result: Result<[CutSubtitleEntry], CutMessageError>? }
        let box = Box()
        let t0 = Date()
        let engine = VideoCutEngine.whisperReady ? "whisper" : "apple"
        Task.detached {
            box.result = await VideoCutEngine.transcribe(url: url, duration: info.duration, locale: lang.locale, job: SpeechJob()) { p in
                FileHandle.standardError.write("CUT ASR \(Int(p * 100))%\n".data(using: .utf8)!)
            }
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 600)
        guard let result = box.result else { print("CUT ASR FAIL timeout"); return 1 }
        switch result {
        case .success(let out):
            print("CUT ASR OK engine=\(engine) lang=\(lang.rawValue) entries=\(out.count) sec=\(Int(Date().timeIntervalSince(t0))) first=\(out.first?.text ?? "")")
            return 0
        case .failure(let err):
            print("CUT ASR FAIL \(err.message)")
            return 1
        }
    }


    // MARK: - 会议纪要 CLI

    static func meetingTranscribeCLI(input: String, languageCode: String, output: String) -> Int32 {
        let url = URL(fileURLWithPath: input)
        guard VideoCutEngine.probe(url) != nil else { print("MEETING ASR FAIL probe"); return 1 }
        let code: String? = (languageCode == "auto" || languageCode.isEmpty) ? nil : languageCode
        let sem = DispatchSemaphore(value: 0)
        final class Box { var result: Result<[CutSubtitleEntry], CutMessageError>? }
        let box = Box()
        let t0 = Date()
        Task.detached {
            box.result = await VideoCutEngine.transcribeAudio(url: url, languageCode: code, job: SpeechJob()) { p in
                FileHandle.standardError.write("MEETING ASR \(Int(p * 100))%\n".data(using: .utf8)!)
            }
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 1800)
        guard let result = box.result else { print("MEETING ASR FAIL timeout"); return 1 }
        switch result {
        case .success(let entries):
            let paras = MeetingEngine.paragraphs(from: entries)
            let text = paras.joined(separator: "\n\n")
            if !output.isEmpty {
                let outURL = URL(fileURLWithPath: output)
                try? FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? text.write(to: outURL, atomically: true, encoding: .utf8)
            }
            let first = String((paras.first ?? "").prefix(80))
            print("MEETING ASR OK lang=\(languageCode) entries=\(entries.count) paragraphs=\(paras.count) chars=\(text.filter { !$0.isWhitespace }.count) sec=\(Int(Date().timeIntervalSince(t0))) first=\(first)")
            return 0
        case .failure(let err):
            print("MEETING ASR FAIL \(err.message)")
            return 1
        }
    }

    static func meetingTranslateCLI(input: String, output: String, targetID: String, mode: String) -> Int32 {
        guard let text = try? String(contentsOfFile: input, encoding: .utf8) else { print("MEETING TRANSLATE FAIL read"); return 1 }
        guard let target = MeetingTarget.all.first(where: { $0.id == targetID }), !target.isNone else {
            print("MEETING TRANSLATE FAIL target=\(targetID)")
            return 1
        }
        let env = ProcessInfo.processInfo.environment
        let cfg = VideoCutEngine.CutLLMConfig(enabled: mode != "free",
                                              baseURL: env["SHOUBIAN_LLM_URL"] ?? "http://127.0.0.1:18500/v1",
                                              model: env["SHOUBIAN_LLM_MODEL"] ?? "",
                                              apiKey: env["SHOUBIAN_LLM_KEY"] ?? VideoCutStore.defaultLLMKey())
        let sem = DispatchSemaphore(value: 0)
        final class Box { var result: Result<String, CutMessageError>? }
        let box = Box()
        let t0 = Date()
        Task.detached {
            box.result = await MeetingEngine.translate(text: text, target: target, llm: cfg, job: SpeechJob()) { p in
                if Int(p * 100) % 25 == 0 {
                    FileHandle.standardError.write("MEETING TRANSLATE \(Int(p * 100))%\n".data(using: .utf8)!)
                }
            }
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 900)
        guard let result = box.result else { print("MEETING TRANSLATE FAIL timeout"); return 1 }
        switch result {
        case .success(let out):
            let outURL = URL(fileURLWithPath: output)
            try? FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            do { try out.write(to: outURL, atomically: true, encoding: .utf8) } catch {
                print("MEETING TRANSLATE FAIL write \(error.localizedDescription)")
                return 1
            }
            let first = String(out.prefix(60)).replacingOccurrences(of: "\n", with: " ")
            print("MEETING TRANSLATE OK mode=\(mode) target=\(target.id) chars=\(out.count) sec=\(Int(Date().timeIntervalSince(t0))) first=\(first)")
            return 0
        case .failure(let err):
            print("MEETING TRANSLATE FAIL \(err.message)")
            return 1
        }
    }

    static func meetingDocxCLI(input: String, output: String, translationPath: String) -> Int32 {
        guard let transcript = try? String(contentsOfFile: input, encoding: .utf8) else { print("MEETING DOCX FAIL read"); return 1 }
        let trans = translationPath.isEmpty ? "" : ((try? String(contentsOfFile: translationPath, encoding: .utf8)) ?? "")
        do {
            let data = try MeetingEngine.docxData(sourceName: URL(fileURLWithPath: input).lastPathComponent,
                                                  languageName: MeetingLanguage.auto.displayName,
                                                  transcript: transcript.trimmingCharacters(in: .whitespacesAndNewlines),
                                                  translation: trans.trimmingCharacters(in: .whitespacesAndNewlines),
                                                  targetName: MeetingTarget.all.first(where: { $0.code == "en" })?.displayName ?? "English")
            let outURL = output.isEmpty ? URL(fileURLWithPath: "/tmp/meeting-test.docx") : URL(fileURLWithPath: output)
            try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: outURL, options: .atomic)
            print("MEETING DOCX OK bytes=\(data.count) path=\(outURL.path)")
            return 0
        } catch {
            print("MEETING DOCX FAIL \(error.localizedDescription)")
            return 1
        }
    }


    static func meetingMicStatusCLI() -> Int32 {
        let s = AVCaptureDevice.authorizationStatus(for: .audio)
        let name: String
        switch s {
        case .authorized: name = "authorized"
        case .denied: name = "denied"
        case .restricted: name = "restricted"
        case .notDetermined: name = "notDetermined"
        @unknown default: name = "unknown"
        }
        print("MEETING MIC status=\(name)")
        return 0
    }


    @MainActor
    static func meetingRecordCLI(seconds: Double) -> Int32 {
        let store = MeetingStore()
        if let t = ProcessInfo.processInfo.environment["SHOUBIAN_LIVE_TARGET"], !t.isEmpty { store.targetID = t }
        if let l = ProcessInfo.processInfo.environment["SHOUBIAN_LIVE_LANG"], !l.isEmpty { store.languageID = l }
        store.startRecording()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        if !store.isRecording {
            print("MEETING RECORD FAIL start err=\(store.errorMessage ?? "-")")
            return 1
        }
        let t0 = Date()
        while Date().timeIntervalSince(t0) < seconds {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        store.stopRecording(transcribe: false)
        guard let url = store.sourceURL else { print("MEETING RECORD FAIL no url"); return 1 }
        let info = VideoCutEngine.probe(url)
        let exists = FileManager.default.fileExists(atPath: url.path)
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        print("MEETING RECORD path=\(url.path) exists=\(exists) bytes=\(size) duration=\(String(format: "%.1f", info?.duration ?? 0)) hasAudio=\(info?.hasAudio ?? false)")
        store.startTranscribe()
        let t1 = Date()
        while Date().timeIntervalSince(t1) < 120 && (store.isTranscribing || (store.transcript.isEmpty && store.errorMessage == nil)) {
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        }
        print("MEETING RECORD TRANSCRIBE status=\(store.statusText) chars=\(store.transcript.count) err=\(store.errorMessage ?? "-")")
        let ok = exists && (info?.hasAudio ?? false) && (info?.duration ?? 0) > seconds * 0.7
        print(ok ? "MEETING RECORD OK" : "MEETING RECORD FAIL")
        return ok ? 0 : 1
    }

    static func updateLatestCLI() -> Int32 {
        let sem = DispatchSemaphore(value: 0)
        final class Box { var code: Int32 = 1 }
        let box = Box()
        Task.detached {
            do {
                let info = try await UpdateEngine.fetchLatest(feed: UpdateEngine.feedURL)
                print("UPDATE LATEST OK version=\(info.version) asset=\(info.assetName) url=\(info.assetURL.absoluteString) size=\(info.size) digest=\(info.digest ?? "nil")")
                box.code = 0
            } catch {
                print("UPDATE LATEST FAIL \(error.localizedDescription)")
            }
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 60)
        return box.code
    }

    @MainActor
    static func meetingLLMTestCLI() -> Int32 {
        let store = MeetingStore()
        print("MEETING LLM CONFIG enabled=\(store.llmEnabled) base=\(store.llmBaseURL) model=\(store.llmModel) keylen=\(store.llmAPIKey.count)")
        store.testLLM()
        let t0 = Date()
        while (store.isTestingLLM || store.llmTestMessage == L("正在测试连接…")) && Date().timeIntervalSince(t0) < 30 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        }
        print("MEETING LLM TEST \(store.llmTestMessage)")
        return store.llmTestMessage.hasPrefix("✓") ? 0 : 1
    }

    @MainActor
    static func meetingLiveTestCLI(seconds: Double) -> Int32 {
        let store = MeetingStore()
        if let t = ProcessInfo.processInfo.environment["SHOUBIAN_LIVE_TARGET"], !t.isEmpty { store.targetID = t }
        if let l = ProcessInfo.processInfo.environment["SHOUBIAN_LIVE_LANG"], !l.isEmpty { store.languageID = l }
        store.startRecording()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        if !store.isRecording {
            print("MEETING LIVE FAIL start err=\(store.errorMessage ?? "-")")
            return 1
        }
        let t0 = Date()
        while Date().timeIntervalSince(t0) < seconds {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        print("MEETING LIVE MID chars=\(store.transcript.count) status=\(store.statusText)")
        store.stopRecording(transcribe: true)
        let t1 = Date()
        while Date().timeIntervalSince(t1) < 90 && store.isTranscribing {
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        }
        let path = store.sourceURL?.path ?? ""
        let exists = FileManager.default.fileExists(atPath: path)
        let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
        print("MEETING LIVE DONE chars=\(store.transcript.count) trans=\(store.translation.count) status=\(store.statusText) file=\(path) bytes=\(size) exists=\(exists) err=\(store.errorMessage ?? "-") text=\(store.transcript.prefix(60).replacingOccurrences(of: "\n", with: " "))")
        let ok = exists && size > 10000 && !store.isTranscribing
        print(ok ? "MEETING LIVE OK" : "MEETING LIVE FAIL")
        return ok ? 0 : 1
    }

    static func updateInstallCLI(feed: String) -> Int32 {
        guard let url = URL(string: feed) else { print("UPDATE TEST FAIL bad feed"); return 1 }
        let sem = DispatchSemaphore(value: 0)
        final class Box { var code: Int32 = 1 }
        let box = Box()
        print("UPDATE TEST START current=\(UpdateEngine.currentVersion) target=\(Bundle.main.bundlePath)")
        Task.detached {
            do {
                let info = try await UpdateEngine.fetchLatest(feed: url)
                print("UPDATE TEST info version=\(info.version) asset=\(info.assetName) size=\(info.size) digest=\(info.digest ?? "nil")")
                let work = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-update-selftest-\(UUID().uuidString)")
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
                let dmg = work.appendingPathComponent(info.assetName)
                try await UpdateEngine.download(info, to: dmg) { p in
                    if Int(p * 100) % 25 == 0 { print("UPDATE TEST download \(Int(p * 100))%") }
                }
                try UpdateEngine.verifySHA256(dmg, digest: info.digest)
                print("UPDATE TEST checksum ok")
                let staged = try await UpdateEngine.stageApp(fromDMG: dmg, workDir: work)
                print("UPDATE TEST staged=\(staged.path)")
                try UpdateEngine.installAndRelaunch(stagedApp: staged, targetApp: Bundle.main.bundlePath)
                print("UPDATE TEST relaunch scheduled")
                box.code = 0
            } catch {
                print("UPDATE TEST FAIL \(error.localizedDescription)")
                box.code = 1
            }
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 600)
        return box.code
    }

    static func whisperInstallCLI() -> Int32 {
        let sem = DispatchSemaphore(value: 0)
        final class Box { var result: Result<Void, CutMessageError>? }
        let box = Box()
        print("WHISPER INSTALL START home=\(NSHomeDirectory())")
        Task.detached {
            box.result = await VideoCutEngine.installWhisper(job: SpeechJob()) { line in
                print("LOG \(line)")
            }
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 900)
        guard let result = box.result else { print("WHISPER INSTALL FAIL timeout"); return 1 }
        switch result {
        case .success:
            print("WHISPER INSTALL OK cli=\(VideoCutEngine.whisperCLI ?? "nil") model=\(VideoCutEngine.whisperModelDir ?? "nil")")
            return 0
        case .failure(let err):
            print("WHISPER INSTALL FAIL \(err.message)")
            return 1
        }
    }

    static func cutLLMCLI(input: String, output: String, targetName: String) -> Int32 {
        guard let text = try? String(contentsOfFile: input, encoding: .utf8) else { print("CUT LLM FAIL read"); return 1 }
        let entries = VideoCutEngine.parseSRT(text)
        guard !entries.isEmpty else { print("CUT LLM FAIL parse"); return 1 }
        guard let target = CutTranslateTarget.allCases.first(where: { $0.rawValue == targetName }), target != .none else {
            print("CUT LLM FAIL target=\(targetName)")
            return 1
        }
        let cfg = VideoCutEngine.CutLLMConfig(enabled: true,
                                              baseURL: ProcessInfo.processInfo.environment["SHOUBIAN_LLM_URL"] ?? "http://127.0.0.1:18500/v1",
                                              model: ProcessInfo.processInfo.environment["SHOUBIAN_LLM_MODEL"] ?? "",
                                              apiKey: ProcessInfo.processInfo.environment["SHOUBIAN_LLM_KEY"] ?? VideoCutStore.defaultLLMKey())
        let sem = DispatchSemaphore(value: 0)
        final class Box { var result: Result<[CutSubtitleEntry], CutMessageError>? }
        let box = Box()
        let t0 = Date()
        Task.detached {
            box.result = await VideoCutEngine.llmTranslate(entries: entries, to: target, config: cfg, job: nil)
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 300)
        guard let result = box.result else { print("CUT LLM FAIL timeout"); return 1 }
        switch result {
        case .success(let out):
            let srt = VideoCutEngine.buildSRT(out)
            let url = URL(fileURLWithPath: output)
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            do { try srt.write(to: url, atomically: true, encoding: .utf8) } catch {
                print("CUT LLM FAIL write \(error.localizedDescription)")
                return 1
            }
            print("CUT LLM OK target=\(target.rawValue) entries=\(out.count) sec=\(Int(Date().timeIntervalSince(t0))) first=\(out.first?.text ?? "")")
            return 0
        case .failure(let err):
            print("CUT LLM FAIL \(err.message)")
            return 1
        }
    }

    static func cutTranslateCLI(input: String, output: String, targetName: String) -> Int32 {
        guard let text = try? String(contentsOfFile: input, encoding: .utf8) else { print("CUT TRANSLATE FAIL read"); return 1 }
        let entries = VideoCutEngine.parseSRT(text)
        guard !entries.isEmpty else { print("CUT TRANSLATE FAIL parse"); return 1 }
        guard let target = CutTranslateTarget.allCases.first(where: { $0.rawValue == targetName }), target != .none else {
            print("CUT TRANSLATE FAIL target=\(targetName)")
            return 1
        }
        let sem = DispatchSemaphore(value: 0)
        final class Box { var result: Result<[CutSubtitleEntry], CutMessageError>? }
        let box = Box()
        Task.detached {
            box.result = await VideoCutEngine.translate(entries: entries, to: target, job: nil)
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 120)
        guard let result = box.result else { print("CUT TRANSLATE FAIL timeout"); return 1 }
        switch result {
        case .success(let out):
            let srt = VideoCutEngine.buildSRT(out)
            let url = URL(fileURLWithPath: output)
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            do { try srt.write(to: url, atomically: true, encoding: .utf8) } catch {
                print("CUT TRANSLATE FAIL write \(error.localizedDescription)")
                return 1
            }
            print("CUT TRANSLATE OK target=\(target.rawValue) entries=\(out.count) first=\(out.first?.text ?? "") path=\(output)")
            return 0
        case .failure(let err):
            print("CUT TRANSLATE FAIL \(err.message)")
            return 1
        }
    }

    static func cutReviewCLI(input: String) -> Int32 {
        let url = URL(fileURLWithPath: input)
        let r = VideoCutEngine.review(url: url)
        let loud = r.loudness.map { String(format: "%.1f", $0) } ?? "-"
        print("CUT REVIEW verdict=\(r.verdict) loudness=\(loud) issues=\(r.issues.count) canFix=\(r.canFixVolume)")
        for i in r.issues { print("  [\(i.level)] \(i.title) — \(i.detail)") }
        return 0
    }

    /// CLI: --currency-test — fetch live rates and print a summary.
    @MainActor
    static func currencyTestCLI() -> Int32 {
        let store = CurrencyStore()
        store.refresh()
        let deadline = Date().addingTimeInterval(40)
        while store.isRefreshing && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        if let err = store.errorMessage {
            print("CURRENCY FAIL \(err)")
            return 1
        }
        guard let cny = store.rates["CNY"], let nzd = store.rates["NZD"], store.rates.count > 100 else {
            print("CURRENCY FAIL missing rates count=\(store.rates.count)")
            return 1
        }
        print("CURRENCY OK base=USD count=\(store.rates.count) USD_CNY=\(String(format: "%.4f", cny)) USD_NZD=\(String(format: "%.4f", nzd)) updated=\(store.updatedText)")
        return 0
    }

    @MainActor
    static func run() -> Int32 {
        var ok = true

        // 1. OFD → PDF via bundled helper
        let ofd = URL(fileURLWithPath: "/Users/jonny/projects/Shoubian/samples/invoice.ofd")
        switch OFDConverter.convert(ofd: ofd) {
        case .success(let pdf):
            if let doc = PDFDocument(url: pdf) {
                let size = ((try? FileManager.default.attributesOfItem(atPath: pdf.path)[.size] as? NSNumber)?.intValue) ?? 0
                print("SELFTEST ofd pages=\(doc.pageCount) bytes=\(size) path=\(pdf.path)")
                if doc.pageCount < 1 {
                    ok = false
                    print("SELFTEST FAIL ofd pageCount")
                }
            } else {
                ok = false
                print("SELFTEST FAIL ofd pdf unreadable")
            }
        case .failure(let e):
            ok = false
            print("SELFTEST FAIL ofd: \(e.localizedDescription)")
        }

        // 2. Images → PDF
        let imgDir = URL(fileURLWithPath: "/Users/jonny/projects/Shoubian/samples/images")
        let files = ((try? FileManager.default.contentsOfDirectory(at: imgDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { ["png", "jpg", "jpeg"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        if files.isEmpty {
            ok = false
            print("SELFTEST FAIL no sample images")
        } else {
            var items: [ImageItem] = []
            for f in files {
                let info = ImageIOInfo.load(url: f)
                let size = ((try? FileManager.default.attributesOfItem(atPath: f.path)[.size] as? NSNumber)?.int64Value) ?? 0
                let rot = f.lastPathComponent.contains("rot") ? 90 : 0
                items.append(ImageItem(id: UUID(), url: f, name: f.lastPathComponent, fileSize: size,
                                       pixelWidth: info.width, pixelHeight: info.height,
                                       rotation: rot, thumbnail: info.thumb))
            }
            let out = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-selftest.pdf")
            try? FileManager.default.removeItem(at: out)
            let settings = PDFSettings(pageSize: .a4, orientation: .auto, fit: .fit, margin: 18, perPage: 1)
            switch PDFBuilder.build(items: items, settings: settings, output: out) {
            case .success(let u):
                if let doc = PDFDocument(url: u) {
                    print("SELFTEST images count=\(items.count) pages=\(doc.pageCount) path=\(u.path)")
                    if doc.pageCount != items.count {
                        ok = false
                        print("SELFTEST FAIL pages mismatch")
                    }
                    for i in 0..<doc.pageCount {
                        if let p = doc.page(at: i) {
                            let b = p.bounds(for: .mediaBox)
                            print("SELFTEST page\(i + 1)=\(Int(b.width))x\(Int(b.height))")
                        }
                    }
                } else {
                    ok = false
                    print("SELFTEST FAIL images pdf unreadable")
                }
            case .failure(let e):
                ok = false
                print("SELFTEST FAIL images: \(e.localizedDescription)")
            }

            let settings2 = PDFSettings(pageSize: .letter, orientation: .landscape, fit: .fill, margin: 0, perPage: 2)
            let out2 = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-selftest2.pdf")
            try? FileManager.default.removeItem(at: out2)
            if case .success(let u2) = PDFBuilder.build(items: items, settings: settings2, output: out2),
               let d2 = PDFDocument(url: u2) {
                let expect = Int(ceil(Double(items.count) / 2.0))
                print("SELFTEST images2 pages=\(d2.pageCount) expect=\(expect)")
                if d2.pageCount != expect {
                    ok = false
                    print("SELFTEST FAIL perPage2")
                }
            } else {
                ok = false
                print("SELFTEST FAIL perPage2 build")
            }
        }

        // 3. ImagesStore full flow (add → load metadata → generate)
        let store = ImagesStore()
        store.outputDir = FileManager.default.temporaryDirectory
        store.outputName = "shoubian-store-test.pdf"
        store.revealAfter = false
        store.add(urls: files)
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline && store.items.contains(where: { $0.thumbnail == nil || $0.pixelWidth == 0 }) {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        let thumbCount = store.items.filter { $0.thumbnail != nil }.count
        print("SELFTEST store items=\(store.items.count) thumbs=\(thumbCount) first=\(store.items.first?.metaText ?? "-")")
        if store.items.isEmpty || thumbCount != store.items.count || store.items.contains(where: { $0.pixelWidth == 0 }) {
            ok = false
            print("SELFTEST FAIL store metadata")
        }
        store.generate()
        let dl2 = Date().addingTimeInterval(10)
        while Date() < dl2 && store.isGenerating {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        if let u = store.lastOutput, let doc = PDFDocument(url: u), doc.pageCount == store.pageCount {
            print("SELFTEST store generated pages=\(doc.pageCount) path=\(u.path)")
        } else {
            ok = false
            print("SELFTEST FAIL store generate: \(store.errorMessage ?? "no output")")
        }

        // 4. ID photo (render → export with 300 DPI metadata)
        let specs = IDPhotoSpec.all
        let us = specs.first { $0.id == "us" }
        print("SELFTEST idphoto specs=\(specs.count) regions=\(IDPhotoSpec.regions.count) us=\(us.map { "\(Int($0.pixelSize.width))x\(Int($0.pixelSize.height))" } ?? "-")")
        if specs.count < 40 || us?.pixelSize != CGSize(width: 600, height: 600) {
            ok = false
            print("SELFTEST FAIL idphoto specs")
        }
        let idStore = IDPhotoStore()
        idStore.outputDir = FileManager.default.temporaryDirectory
        idStore.revealAfter = false
        idStore.format = .jpg
        idStore.background = .blue
        idStore.spec = IDPhotoSpec.all[0]
        if let f = files.first, let cg = IDPhotoProcessor.loadCGImage(url: f, maxPixel: 1200) {
            idStore.sourceImage = cg
            let ps = idStore.spec.pixelSize
            if let rendered = idStore.renderPhoto() {
                print("SELFTEST idphoto render=\(rendered.width)x\(rendered.height) expect=\(Int(ps.width))x\(Int(ps.height))")
                if rendered.width != Int(ps.width) || rendered.height != Int(ps.height) {
                    ok = false
                    print("SELFTEST FAIL idphoto render size")
                }
            } else {
                ok = false
                print("SELFTEST FAIL idphoto render nil")
            }
            idStore.outputName = "shoubian-idphoto-test"
            if idStore.export(), let u = idStore.lastOutput,
               let src = CGImageSourceCreateWithURL(u as CFURL, nil),
               let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
                let dpiW = (props[kCGImagePropertyDPIWidth] as? Double) ?? 0
                let pw = (props[kCGImagePropertyPixelWidth] as? Int) ?? 0
                let ph = (props[kCGImagePropertyPixelHeight] as? Int) ?? 0
                print("SELFTEST idphoto export=\(u.lastPathComponent) px=\(pw)x\(ph) dpi=\(Int(dpiW.rounded()))")
                if abs(dpiW - 300) > 1 || pw != Int(ps.width) || ph != Int(ps.height) {
                    ok = false
                    print("SELFTEST FAIL idphoto export metadata")
                }
            } else {
                ok = false
                print("SELFTEST FAIL idphoto export: \(idStore.errorMessage ?? "no output")")
            }
            // 6-inch sheet layout: 8× 一寸 (1205×1795 px @300dpi)
            if let sheet = idStore.renderSheet(layout: .oneInch8, cutLines: true) {
                print("SELFTEST sheet8 px=\(sheet.width)x\(sheet.height)")
                if sheet.width != 1205 || sheet.height != 1795 {
                    ok = false
                    print("SELFTEST FAIL sheet8 size")
                }
            } else {
                ok = false
                print("SELFTEST FAIL sheet8 render")
            }
            let sheetDir = FileManager.default.temporaryDirectory
            if let j = idStore.exportSheet(layout: .oneInch8, cutLines: true, format: .jpg, dir: sheetDir, baseName: "shoubian-sheet-test.jpg"),
               let src = CGImageSourceCreateWithURL(j as CFURL, nil),
               let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
                let dpi = (props[kCGImagePropertyDPIWidth] as? Double) ?? 0
                let pw = (props[kCGImagePropertyPixelWidth] as? Int) ?? 0
                let ph = (props[kCGImagePropertyPixelHeight] as? Int) ?? 0
                print("SELFTEST sheet jpg=\(j.lastPathComponent) px=\(pw)x\(ph) dpi=\(Int(dpi.rounded()))")
                if abs(dpi - 300) > 1 || pw != 1205 || ph != 1795 {
                    ok = false
                    print("SELFTEST FAIL sheet jpg metadata")
                }
            } else {
                ok = false
                print("SELFTEST FAIL sheet jpg export")
            }
            if let p = idStore.exportSheet(layout: .twoInch4, cutLines: true, format: .pdf, dir: sheetDir, baseName: "shoubian-sheet-test.pdf"),
               let doc = PDFDocument(url: p), let page = doc.page(at: 0) {
                let b = page.bounds(for: .mediaBox)
                print("SELFTEST sheet pdf pages=\(doc.pageCount) size=\(Int(b.width))x\(Int(b.height))")
                if doc.pageCount != 1 || abs(b.width - 289.13) > 1 || abs(b.height - 430.87) > 1 {
                    ok = false
                    print("SELFTEST FAIL sheet pdf")
                }
            } else {
                ok = false
                print("SELFTEST FAIL sheet pdf export")
            }
            // Auto layout for any spec: US 2×2in → 1×2, Japan 45×45 → 2×3, Vietnam 40×60 → 2×2
            if let usSpec = IDPhotoSpec.all.first(where: { $0.id == "us" }),
               let jpSpec = IDPhotoSpec.all.first(where: { $0.id == "jp" }),
               let vnSpec = IDPhotoSpec.all.first(where: { $0.id == "vn" }) {
                let usPlan = IDPhotoSheetLayout.autoCurrent.plan(for: usSpec)
                let jpPlan = IDPhotoSheetLayout.autoCurrent.plan(for: jpSpec)
                let vnPlan = IDPhotoSheetLayout.autoCurrent.plan(for: vnSpec)
                print("SELFTEST sheet auto us=\(usPlan.cols)x\(usPlan.rows) jp=\(jpPlan.cols)x\(jpPlan.rows) vn=\(vnPlan.cols)x\(vnPlan.rows) vn_landscape=\(vnPlan.landscape)")
                if usPlan.count != 2 || usPlan.landscape || jpPlan.count != 6 || vnPlan.count != 4 || vnPlan.landscape {
                    ok = false
                    print("SELFTEST FAIL sheet auto plans")
                }
                idStore.spec = usSpec
                if let cg = idStore.renderSheet(layout: .autoCurrent, cutLines: true),
                   let j = idStore.exportSheet(layout: .autoCurrent, cutLines: true, format: .jpg, dir: sheetDir, baseName: "shoubian-sheet-auto-test.jpg") {
                    print("SELFTEST sheet auto rendered=\(cg.width)x\(cg.height) file=\(j.lastPathComponent)")
                    if cg.width != 1205 || cg.height != 1795 {
                        ok = false
                        print("SELFTEST FAIL sheet auto size")
                    }
                } else {
                    ok = false
                    print("SELFTEST FAIL sheet auto render")
                }
                idStore.spec = IDPhotoSpec.all[0]
            } else {
                ok = false
                print("SELFTEST FAIL sheet auto specs")
            }
        } else {
            ok = false
            print("SELFTEST FAIL idphoto source image")
        }

        // 5. Optional portrait pipeline check (face detect + Vision cutout) when a sample exists
        let portrait = URL(fileURLWithPath: "/Users/jonny/projects/Shoubian/samples/idphoto/portrait.jpg")
        if FileManager.default.fileExists(atPath: portrait.path),
           let pcg = IDPhotoProcessor.loadCGImage(url: portrait, maxPixel: 1600) {
            let face = IDPhotoProcessor.detectFace(in: pcg)
            let cut = IDPhotoProcessor.makeCutout(of: pcg)
            print("SELFTEST idphoto portrait face=\(face == nil ? "none" : "detected") cutout=\(cut == nil ? "failed" : "ok(\(cut!.width)x\(cut!.height))")")
            if face == nil || cut == nil {
                ok = false
                print("SELFTEST FAIL idphoto portrait pipeline")
            }
        }

        // 6. Parcel decode (offline fixture)
        let fixture = """
        {"message":"ok","nu":"SF1234567890123","ischeck":"1","condition":"F00","com":"shunfeng","status":"200","state":"3","data":[{"time":"2026-12-17 18:04:22","ftime":"2026-12-17 18:04:22","location":"广东省广州市","context":"快件已揽收"},{"time":"2026-12-18 09:00:00","ftime":"2026-12-18 09:00:00","location":"广东省广州市","context":"快件已签收"}]}
        """
        if let d = fixture.data(using: .utf8),
           let r = try? ParcelAPI.decodeQuery(data: d, number: "SF1234567890123", carrierCode: "shunfeng", carrierName: "顺丰速运") {
            print("SELFTEST parcel carrier=\(r.carrierName) status=\(r.statusText) events=\(r.events.count) first=\(r.events.first?.context ?? "-")")
            if r.events.count != 2 || r.statusText != "已签收" || r.events.first?.context != "快件已签收" {
                ok = false
                print("SELFTEST FAIL parcel decode")
            }
        } else {
            ok = false
            print("SELFTEST FAIL parcel decode")
        }

        // 7. Archive compress/extract (zip / 7z / tar.gz + encrypted zip)
        let arch = ArchiveStore()
        let archRoot = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-archive-test-\(Int.random(in: 1000...9999))", isDirectory: true)
        try? FileManager.default.createDirectory(at: archRoot, withIntermediateDirectories: true)
        arch.outputDir = archRoot
        arch.revealAfter = false
        let srcDir = archRoot.appendingPathComponent("src", isDirectory: true)
        try? FileManager.default.createDirectory(at: srcDir.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try? "hello archive".write(to: srcDir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        try? "second file".write(to: srcDir.appendingPathComponent("sub/b.txt"), atomically: true, encoding: .utf8)
        for fmt in [ArchiveCreateFormat.zip, .sevenZip, .tarGz] {
            arch.clearItems()
            arch.addItems([srcDir])
            arch.format = fmt
            arch.outputName = "selftest-\(fmt.ext)"
            arch.compress()
            let d1 = Date().addingTimeInterval(15)
            while Date() < d1 && arch.isWorking { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            guard let out = arch.lastOutputURL, FileManager.default.fileExists(atPath: out.path) else {
                ok = false
                print("SELFTEST FAIL archive compress \(fmt.rawValue): \(arch.errorMessage ?? "no output")")
                continue
            }
            arch.selectArchive(out)
            let d2 = Date().addingTimeInterval(10)
            while Date() < d2 && arch.isInspecting { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            let entryCount = arch.archiveEntries.count
            let dest = archRoot.appendingPathComponent("out-\(fmt.ext)", isDirectory: true)
            arch.destination = dest
            arch.password = ""
            arch.extract()
            let d3 = Date().addingTimeInterval(15)
            while Date() < d3 && arch.isWorking { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            let contentA = (try? String(contentsOf: dest.appendingPathComponent("src/a.txt"), encoding: .utf8)) ?? ""
            let contentB = (try? String(contentsOf: dest.appendingPathComponent("src/sub/b.txt"), encoding: .utf8)) ?? ""
            let sz = ((try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? NSNumber)?.int64Value) ?? 0
            let good = contentA == "hello archive" && contentB == "second file" && entryCount >= 2
            print("SELFTEST archive \(fmt.rawValue) bytes=\(sz) entries=\(entryCount) files=\(good)")
            if !good {
                ok = false
                print("SELFTEST FAIL archive \(fmt.rawValue): \(arch.errorMessage ?? "")")
            }
        }
        if let z = ArchiveEngine.bundled7zz {
            let enc = archRoot.appendingPathComponent("enc.zip")
            _ = ArchiveEngine.run(z, ["a", "-tzip", "-psecret123", "-y", enc.path, "src"], cwd: archRoot)
            arch.selectArchive(enc)
            let d = Date().addingTimeInterval(10)
            while Date() < d && arch.isInspecting { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            let encFlag = arch.archiveEncrypted
            let encOut = archRoot.appendingPathComponent("enc-out", isDirectory: true)
            arch.destination = encOut
            arch.password = "secret123"
            arch.extract()
            let d2 = Date().addingTimeInterval(15)
            while Date() < d2 && arch.isWorking { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            let okEnc = FileManager.default.fileExists(atPath: encOut.appendingPathComponent("src/a.txt").path)
            print("SELFTEST archive encrypted flag=\(encFlag) extracted=\(okEnc)")
            if !okEnc {
                ok = false
                print("SELFTEST FAIL archive encrypted: \(arch.errorMessage ?? "")")
            }
        } else {
            ok = false
            print("SELFTEST FAIL archive: 7zz missing")
        }
        try? FileManager.default.removeItem(at: archRoot)

        // 8. Video download helpers (offline parsers)
        let infoFixture = "测试视频标题\u{1F}演示作者\u{1F}95.5\u{1F}youtube\u{1F}https://i.ytimg.com/vi/x/hq.jpg\u{1F}https://www.youtube.com/watch?v=x"
        if let vinfo = VideoEngine.parseInfoOutput(infoFixture) {
            let p1 = VideoEngine.parseProgress("[download]  42.3% of 12.00MiB at 1.00MiB/s ETA 00:08") ?? -1
            let p2 = VideoEngine.parseProgress("[download] 100% of 12.00MiB in 00:05 at 2.00MiB/s") ?? -1
            print("SELFTEST video info=\(vinfo.title) platform=\(vinfo.platformName) dur=\(vinfo.durationText) progress=\(p1)/\(p2)")
            if vinfo.title != "测试视频标题" || vinfo.platformName != "YouTube" || abs(p1 - 0.423) > 0.001 || p2 != 1.0 {
                ok = false
                print("SELFTEST FAIL video parsers")
            }
        } else {
            ok = false
            print("SELFTEST FAIL video info parse")
        }
        if VideoEngine.bundledYTDlp == nil {
            ok = false
            print("SELFTEST FAIL video yt-dlp missing")
        }
        // 抖音详情接口解析（免 Cookie 通道）
        let dyFixture = #"{"aweme_detail":{"aweme_id":"7720639157957086507","desc":"抖音测试标题","author":{"nickname":"演示作者"},"video":{"duration":246643,"width":720,"height":1280,"cover":{"url_list":["https://example.com/cover.jpg"]},"bit_rate":[{"gear_name":"normal_720_0","bit_rate":1248855,"play_addr":{"width":720,"height":1280,"url_list":["https://example.com/v720.mp4"],"data_size":38502695}},{"gear_name":"adapt_540_1","bit_rate":456274,"play_addr":{"width":576,"height":1024,"url_list":["https://example.com/v540.mp4"],"data_size":20000000}}]}}}"#
        if let dy = VideoEngine.parseDouyinDetailJSON(Data(dyFixture.utf8)) {
            print("SELFTEST douyin detail title=\(dy.info.title) author=\(dy.info.uploader) gears=\(dy.gears.count) best=\(dy.gears.max(by: { $0.bitrate < $1.bitrate })?.height ?? 0)p")
            if dy.info.title != "抖音测试标题" || dy.info.uploader != "演示作者" || dy.gears.count != 2
                || dy.info.durationText != "4:07" || dy.info.platformName != "抖音"
                || VideoEngine.douyinID(from: "https://www.douyin.com/video/7720639157957086507") != "7720639157957086507" {
                ok = false
                print("SELFTEST FAIL douyin detail parse")
            }
        } else {
            ok = false
            print("SELFTEST FAIL douyin detail parse")
        }

        // 抖音受限作品提示（私密账号等）
        let dyFilterFixture = #"{"aweme_detail":null,"filter_detail":{"aweme_id":"1","filter_reason":"author_secret","notice":"作品暂时无法查看","detail_msg":"Ta已开启私密账号，关注请求通过后即可查看"}}"#
        if let fmsg = VideoEngine.parseDouyinFilterMessage(Data(dyFilterFixture.utf8)) {
            print("SELFTEST douyin filter=\(fmsg.prefix(24))")
            if !fmsg.contains("私密账号") { ok = false; print("SELFTEST FAIL douyin filter message") }
        } else {
            ok = false
            print("SELFTEST FAIL douyin filter message")
        }

        // 分享文案提取 + 短链规范化（抖音 / 小红书）
        let shareText = "7.29 复制打开抖音，看看【某人的作品】 https://v.douyin.com/iAbCdEf/ 复制此链接"
        let extracted = VideoEngine.extractURL(from: shareText)
        let dyNormalized = VideoEngine.normalizeVideoURL("https://www.iesdouyin.com/share/video/6961737553342991651/?region=CN")
        let xhsNormalized = VideoEngine.normalizeVideoURL("https://www.xiaohongshu.com/discovery/item/674051740000000007027a15?xsec_token=abc")
        print("SELFTEST video share extract=\(extracted) dy=\(dyNormalized) xhs_has_token=\(xhsNormalized.contains("xsec_token=abc"))")
        if extracted != "https://v.douyin.com/iAbCdEf/"
            || dyNormalized != "https://www.douyin.com/video/6961737553342991651"
            || !xhsNormalized.contains("xsec_token=abc")
            || !VideoEngine.isShortLink("http://xhslink.com/a/xyz") {
            ok = false
            print("SELFTEST FAIL video share link handling")
        }

        // 10. Markdown: parser / HTML / DOCX / PDF export
        let mdSample = "# 标题测试\n\n正文**粗体**和`代码`。\n\n- 项目 A\n- 项目 B\n\n| 列1 | 列2 |\n| --- | --- |\n| a | b |\n\n```swift\nlet x = 1\n```\n"
        let mdBlocks = MDParser.parse(mdSample)
        let mdHTML = MarkdownHTML.bodyHTML(mdSample)
        let hasH1 = mdBlocks.contains { b in
            if case .heading(1, "标题测试") = b { return true }
            return false
        }
        print("SELFTEST markdown blocks=\(mdBlocks.count) h1=\(mdHTML.contains("<h1>标题测试</h1>")) table=\(mdHTML.contains("<table>")) bold=\(mdHTML.contains("<strong>粗体</strong>")) code=\(mdHTML.contains("<code>代码</code>"))")
        if !hasH1 || !mdHTML.contains("<table>") || !mdHTML.contains("<strong>粗体</strong>") || !mdHTML.contains("<code>代码</code>") {
            ok = false
            print("SELFTEST FAIL markdown parse/html")
        }
        let mdDir = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-md-test-\(Int.random(in: 1000...9999))", isDirectory: true)
        try? FileManager.default.createDirectory(at: mdDir, withIntermediateDirectories: true)
        do {
            let docxData = try MarkdownDocx.build(markdown: mdSample, title: "测试文档")
            let docxURL = mdDir.appendingPathComponent("test.docx")
            try docxData.write(to: docxURL, options: .atomic)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
            p.arguments = ["-p", docxURL.path, "word/document.xml"]
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = pipe
            try p.run()
            let xmlData = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            let xml = String(data: xmlData, encoding: .utf8) ?? ""
            let docxOK = p.terminationStatus == 0 && xml.contains("标题测试") && xml.contains("粗体") && xml.contains("w:tbl")
            print("SELFTEST markdown docx bytes=\(docxData.count) xml_ok=\(docxOK)")
            if !docxOK {
                ok = false
                print("SELFTEST FAIL markdown docx")
            }
        } catch {
            ok = false
            print("SELFTEST FAIL markdown docx: \(error.localizedDescription)")
        }
        do {
            let pdfURL = mdDir.appendingPathComponent("test.pdf")
            let mdPDFSource = "# 标题测试\n\n正文**粗体**内容。\n\n| 列1 | 列2 |\n| --- | --- |\n| a | b |\n"
            if let data = MarkdownPDFRenderer.render(markdown: mdPDFSource, title: "测试文档"), !data.isEmpty {
                try? data.write(to: pdfURL, options: .atomic)
            }
            if let doc = PDFDocument(url: pdfURL), doc.pageCount > 0 {
                let first = doc.page(at: 0)?.bounds(for: .mediaBox) ?? .zero
                let text = doc.string ?? ""
                let textOK = text.contains("标题测试") || text.contains("粗体")
                print("SELFTEST markdown pdf pages=\(doc.pageCount) size=\(Int(first.width))x\(Int(first.height)) text=\(textOK)")
                if !textOK {
                    ok = false
                    print("SELFTEST FAIL markdown pdf text")
                }
            } else {
                ok = false
                print("SELFTEST FAIL markdown pdf export")
            }
        }
        try? FileManager.default.removeItem(at: mdDir)

        // 11. Currency converter (offline fixture + cross rates)
        let rateFixture = #"{"result":"success","base_code":"USD","time_last_update_unix":1797660000,"time_next_update_unix":1797746400,"rates":{"USD":1,"CNY":6.71,"NZD":1.86,"JPY":161.7,"EUR":0.93}}"#
        do {
            let r = try CurrencyAPI.parse(Data(rateFixture.utf8))
            let s = CurrencyStore()
            s.rates = r.rates
            s.updatedAt = r.updatedAt
            s.nextUpdateAt = r.nextUpdateAt
            s.amountText = "100"
            s.fromCode = "USD"
            s.toCode = "CNY"
            let cny = s.convertedValue ?? 0
            let line = s.rateLine
            s.swapCurrencies()
            let back = s.convertedValue ?? 0
            print("SELFTEST currency base=\(r.base) count=\(r.rates.count) usd_cny=\(String(format: "%.2f", cny)) swap=\(String(format: "%.3f", back)) rate=\(line)")
            if r.base != "USD" || r.rates.count != 5 || abs(cny - 671) > 0.001 || abs(back - 100.0 / 6.71) > 0.001 || !line.contains("6.71") {
                ok = false
                print("SELFTEST FAIL currency conversion")
            }
        } catch {
            ok = false
            print("SELFTEST FAIL currency parse: \(error.localizedDescription)")
        }

        // 12. Video quick-cut: pause detection rules (offline)
        if !VideoCutEngine.selftest() {
            ok = false
            print("SELFTEST FAIL videoCut")
        }


        // 13. 会议纪要：Markdown / DOCX 导出与语言目录（离线）
        do {
            let mdSample = MeetingEngine.buildMarkdown(sourceName: "demo.m4a", languageName: "中文", transcript: "第一段会议内容。\n\n第二段会议内容。", translation: "First paragraph.\n\nSecond paragraph.", targetName: "English")
            let data = try MarkdownDocx.build(markdown: mdSample, title: L("会议纪要"))
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-meeting-selftest-\(UUID().uuidString).docx")
            try data.write(to: tmp, options: .atomic)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
            p.arguments = ["-p", tmp.path, "word/document.xml"]
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = pipe
            try p.run()
            let xmlData = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            let xml = String(data: xmlData, encoding: .utf8) ?? ""
            let titleOK = xml.contains("会议纪要") || xml.contains("Meeting Minutes")
            let docOK = p.terminationStatus == 0 && titleOK && xml.contains("第一段会议内容") && xml.contains("First paragraph")
            let langs = MeetingLanguage.all.count
            let targets = MeetingTarget.all.count
            let chunkCount = MeetingEngine.chunkForFree("Hello world. This is a test sentence.").chunks.count
            print("SELFTEST meeting docx=\(docOK) langs=\(langs) targets=\(targets) chunks=\(chunkCount)")
            try? FileManager.default.removeItem(at: tmp)
            if !docOK || langs < 80 || targets < 60 || chunkCount < 1 {
                ok = false
                print("SELFTEST FAIL meeting")
            }
        } catch {
            ok = false
            print("SELFTEST FAIL meeting: \(error.localizedDescription)")
        }

        print(ok ? "SELFTEST PASS" : "SELFTEST FAIL")
        return ok ? 0 : 1
    }
}
