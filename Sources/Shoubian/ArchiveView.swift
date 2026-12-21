import SwiftUI
import AppKit

struct ArchiveView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: ArchiveStore
    @State private var dragOver = false
    @State private var showSuccess = false
    @State private var successURL: URL?
    @State private var successTitle = ""
    @State private var successMessage = ""

    var body: some View {
        VStack(spacing: 0) {
            topbar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: 0) {
                leftArea
                Rectangle().fill(Color(hex: 0xEDEDF0)).frame(width: 1)
                rightRail
            }
        }
        .background(Color.white)
        .onChange(of: store.lastOutputURL) { _, url in
            guard let url else { return }
            successURL = url
            successTitle = store.lastOutputLabel
            successMessage = url.lastPathComponent
            showSuccess = true
            let detail = store.lastOutputDetail.isEmpty ? store.lastOutputLabel : store.lastOutputDetail
            app.addRecent(path: url.path, name: url.lastPathComponent, tool: "archive", detail: detail)
            if store.revealAfter {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        }
        .alert(successTitle, isPresented: $showSuccess) {
            Button("在访达中显示") {
                if let u = successURL { NSWorkspace.shared.activateFileViewerSelecting([u]) }
            }
            Button("好", role: .cancel) { }
        } message: {
            Text(successMessage)
        }
        .alert("操作失败", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { }
        } message: {
            Text(LocalizedStringKey(store.errorMessage ?? ""))
        }
    }

    // MARK: top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("压缩解压").font(.system(size: 19, weight: .semibold))
            Text("压缩 ZIP / 7Z / TAR.GZ… · 解压 RAR / 7Z / ZIP / TAR / ISO 等常见归档格式")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
                .lineLimit(1)
            Spacer()
            ChipView(icon: "lock.fill", text: "本地处理 · 文件不上传")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: left area

    private var leftArea: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                modeTab(.compress, icon: "archivebox", title: "压缩文件")
                modeTab(.extract, icon: "arrow.down.doc", title: "解压文件")
                Spacer()
            }
            .padding(.horizontal, 26)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    dropzone
                    if store.mode == .compress {
                        compressContent
                    } else {
                        extractContent
                    }
                }
                .padding(.horizontal, 26)
                .padding(.bottom, 16)
            }

            if store.mode == .compress {
                compressFooter
                    .padding(.horizontal, 26)
                    .padding(.bottom, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func modeTab(_ m: ArchiveMode, icon: String, title: String) -> some View {
        let active = store.mode == m
        return Button {
            store.mode = m
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12, weight: .medium))
                Text(LocalizedStringKey(title)).font(.system(size: 12.5, weight: active ? .semibold : .regular))
            }
            .foregroundColor(active ? .white : Color(hex: 0x3A3A3E))
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(
                active
                ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x19B6C9), Color(hex: 0x0B8FA3)], startPoint: .top, endPoint: .bottom))
                : AnyShapeStyle(Color(hex: 0xF3F3F5)),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(active ? Color.clear : Color(hex: 0xE1E1E5), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var dropzone: some View {
        Button {
            if store.mode == .compress {
                chooseFiles()
            } else {
                chooseArchive()
            }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "arrow.up.to.line.compact")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color(hex: 0x0B8FA3))
                if store.mode == .compress {
                    Text("拖入文件或文件夹到这里，或 ")
                        .font(.system(size: 12.5))
                        .foregroundColor(Color(hex: 0x4A4A50))
                    + Text("点击选择")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(Color(hex: 0x0B8FA3))
                    Text("任意文件 / 文件夹，保留目录结构")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0x93939A))
                        .padding(.leading, 3)
                } else {
                    Text("拖入压缩包到这里，或 ")
                        .font(.system(size: 12.5))
                        .foregroundColor(Color(hex: 0x4A4A50))
                    + Text("点击选择压缩包")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(Color(hex: 0x0B8FA3))
                    Text("ZIP / RAR / 7Z / TAR / GZ / BZ2 / XZ / ISO / DMG…")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0x93939A))
                        .padding(.leading, 3)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(
                LinearGradient(colors: [Color(hex: 0xF5FCFD), Color(hex: 0xEFF9FB)], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(dragOver ? Color(hex: 0x0B8FA3) : Color(hex: 0xBFE3E8), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onDrop(of: [.fileURL], isTargeted: $dragOver) { providers in
            app.handleDropProviders(providers)
        }
        .padding(.top, 2)
    }

    // MARK: compress content

    @ViewBuilder
    private var compressContent: some View {
        HStack(spacing: 4) {
            Text("待压缩文件")
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x86868B))
            Spacer()
            Text(LF("共 %@ 项 · %@", String(store.items.count), formatBytes(store.totalBytes())))
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x86868B))
                .monospacedDigit()
        }
        .padding(.top, 14)
        .padding(.bottom, 8)
        .padding(.horizontal, 2)

        if store.items.isEmpty {
            VStack(spacing: 9) {
                Image(systemName: "archivebox")
                    .font(.system(size: 30, weight: .light))
                    .foregroundColor(Color(hex: 0x0B8FA3))
                Text("还没有待压缩的文件")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Color(hex: 0x4A4A50))
                Text("拖入或选择任意文件 / 文件夹，再点右侧「压缩」")
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x9A9AA0))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 44)
            .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(DashBorder(color: Color(hex: 0xDDE8EA), radius: 12))
        } else {
            VStack(spacing: 0) {
                ForEach(Array(store.items.enumerated()), id: \.element.id) { idx, item in
                    ArchiveItemRow(item: item) { store.removeItem(item.id) }
                    if idx < store.items.count - 1 {
                        Rectangle().fill(Color(hex: 0xF0F0F3)).frame(height: 1).padding(.leading, 58)
                    }
                }
            }
            .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 1))
        }
    }

    private var compressFooter: some View {
        HStack(spacing: 8) {
            Button {
                chooseFiles()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus").font(.system(size: 10, weight: .semibold))
                    Text("添加文件")
                }
            }
            .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 12))

            Button {
                chooseFolder()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "folder.badge.plus").font(.system(size: 10.5))
                    Text("添加文件夹")
                }
            }
            .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 12))

            Spacer()

            if !store.items.isEmpty {
                Button("清空") { store.clearItems() }
                    .buttonStyle(PlainLinkButtonStyle(fontSize: 11.5))
            }
        }
    }

    // MARK: extract content

    @ViewBuilder
    private var extractContent: some View {
        HStack(spacing: 4) {
            Text("压缩包")
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x86868B))
            Spacer()
            if let u = store.archiveURL {
                Text(u.lastPathComponent)
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0x86868B))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.top, 14)
        .padding(.bottom, 8)
        .padding(.horizontal, 2)

        if store.archiveURL == nil {
            VStack(spacing: 9) {
                Image(systemName: "arrow.down.doc")
                    .font(.system(size: 30, weight: .light))
                    .foregroundColor(Color(hex: 0x0B8FA3))
                Text("还没有选择压缩包")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Color(hex: 0x4A4A50))
                Text("拖入或选择一个压缩包，查看内容并解压（支持加密压缩包）")
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x9A9AA0))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 44)
            .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(DashBorder(color: Color(hex: 0xDDE8EA), radius: 12))
        } else if let u = store.archiveURL {
            // info card
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 17))
                    .foregroundColor(.white)
                    .frame(width: 40, height: 40)
                    .background(
                        LinearGradient(colors: [Color(hex: 0x34C3D4), Color(hex: 0x0B8FA3)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(u.lastPathComponent)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(Theme.text)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if store.archiveEncrypted {
                            HStack(spacing: 3) {
                                Image(systemName: "lock.fill").font(.system(size: 8.5))
                                Text("需要密码").font(.system(size: 10, weight: .medium))
                            }
                            .foregroundColor(Color(hex: 0xC58B1A))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(hex: 0xC58B1A).opacity(0.12), in: Capsule())
                        }
                    }
                    Text(store.formatLabel() + " · " + formatBytes(store.archiveSize) + (store.isInspecting ? L(" · 正在读取内容…") : LF(" · 共 %@ 个条目", String(store.archiveEntries.count))))
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: 0x8C8C92))
                        .monospacedDigit()
                }
                Spacer(minLength: 6)
                Button("更换…") { chooseArchive() }
                    .buttonStyle(PlainLinkButtonStyle(fontSize: 11.5))
            }
            .padding(12)
            .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 1))

            if store.isInspecting {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在读取压缩包内容…").font(.system(size: 11.5)).foregroundColor(Theme.sub)
                }
                .padding(.top, 12)
                .padding(.horizontal, 2)
            } else if !store.archiveEntries.isEmpty {
                let shown = Array(store.archiveEntries.prefix(200))
                VStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { idx, e in
                        HStack(spacing: 8) {
                            Image(systemName: e.isDir ? "folder.fill" : "doc.fill")
                                .font(.system(size: 11))
                                .foregroundColor(e.isDir ? Color(hex: 0xE8A23A) : Color(hex: 0x8FA9C6))
                                .frame(width: 14)
                            Text(e.path)
                                .font(.system(size: 11.5))
                                .foregroundColor(Color(hex: 0x3C3C40))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 6)
                            if !e.isDir && e.size > 0 {
                                Text(archiveSizeText(e.size))
                                    .font(.system(size: 10.5))
                                    .foregroundColor(Color(hex: 0x9A9AA0))
                                    .monospacedDigit()
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        if idx < shown.count - 1 {
                            Rectangle().fill(Color(hex: 0xF4F4F6)).frame(height: 1)
                        }
                    }
                    if store.archiveEntries.count > shown.count {
                        Text(LF("仅预览前 %@ 项，共 %@ 个条目", String(shown.count), String(store.archiveEntries.count)))
                            .font(.system(size: 10.5))
                            .foregroundColor(Color(hex: 0x9A9AA0))
                            .padding(.vertical, 8)
                    }
                }
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 1))
                .padding(.top, 12)
            }
        }
    }

    // MARK: right rail

    private var rightRail: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(LocalizedStringKey(store.mode == .compress ? "压缩设置" : "解压设置"))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Color(hex: 0x86868B))
                .padding(.bottom, 12)

            if store.mode == .compress {
                compressRail
            } else {
                extractRail
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 14)
        .frame(width: 278)
        .background(Color(hex: 0xFAFAFB))
    }

    @ViewBuilder
    private var compressRail: some View {
        field("压缩格式") {
            Picker("", selection: $store.format) {
                ForEach(ArchiveCreateFormat.allCases) { f in
                    Text(LocalizedStringKey(f.rawValue)).tag(f)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 242, alignment: .leading)
            Text(LocalizedStringKey(store.format.note))
                .font(.system(size: 10))
                .foregroundColor(Color(hex: 0x8C8C92))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 3)
        }

        field("文件名") {
            TextField("", text: $store.outputName)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE1E1E6), lineWidth: 1))
                .frame(width: 242)
        }

        field("保存到") {
            HStack(spacing: 7) {
                Image(systemName: "folder").font(.system(size: 12.5)).foregroundColor(Theme.sub)
                Text(store.outputDir.lastPathComponent)
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: 0x2C2C2E))
                    .lineLimit(1)
                Spacer()
                Button("更改…") { chooseOutputDir() }
                    .buttonStyle(PlainLinkButtonStyle(fontSize: 11.5))
            }
            .frame(width: 242)
        }

        Toggle("压缩后在访达中显示", isOn: $store.revealAfter)
            .toggleStyle(.checkbox)
            .font(.system(size: 11.5))
            .foregroundColor(Color(hex: 0x4A4A50))
            .padding(.top, 2)

        Spacer(minLength: 8)

        if store.isWorking {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(LocalizedStringKey(store.progressText))
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.sub)
            }
            .frame(width: 242, alignment: .leading)
            .padding(.bottom, 8)
        }

        Button {
            store.compress()
        } label: {
            Text(store.isWorking ? L("正在压缩…") : LF("压缩（%@ 项）", String(store.items.count)))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(PrimaryButtonStyle(height: 38, horizontal: 12, fontSize: 13))
        .disabled(store.items.isEmpty || store.isWorking)
        .frame(width: 242)

        HStack(spacing: 5) {
            Image(systemName: "lock.fill").font(.system(size: 9.5))
            Text("内置 7-Zip 引擎 · 本机处理不上传")
                .font(.system(size: 10.5))
        }
        .foregroundColor(Color(hex: 0x9A9AA0))
        .frame(width: 242, alignment: .center)
        .padding(.top, 9)
    }

    @ViewBuilder
    private var extractRail: some View {
        field("解压到") {
            HStack(spacing: 7) {
                Image(systemName: "folder").font(.system(size: 12.5)).foregroundColor(Theme.sub)
                Text(store.resolvedDestination().lastPathComponent)
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: 0x2C2C2E))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("更改…") { chooseDest() }
                    .buttonStyle(PlainLinkButtonStyle(fontSize: 11.5))
            }
            .frame(width: 242)
            if store.archiveURL != nil {
                HStack(spacing: 6) {
                    Text(abbreviatePath(store.resolvedDestination()))
                        .font(.system(size: 10))
                        .foregroundColor(Color(hex: 0x9A9AA0))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(store.resolvedDestination().path)
                    Spacer(minLength: 2)
                    if store.destination != nil {
                        Button("恢复默认") { store.destination = nil }
                            .buttonStyle(PlainLinkButtonStyle(fontSize: 10.5))
                    }
                }
                .frame(width: 242)
                .padding(.top, 3)
            }
        }

        field("密码（选填）") {
            TextField("加密压缩包请填写密码", text: $store.password)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE1E1E6), lineWidth: 1))
                .frame(width: 242)
            if store.archiveEncrypted {
                Text("该压缩包已加密，解压前需输入密码")
                    .font(.system(size: 10))
                    .foregroundColor(Color(hex: 0xC58B1A))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
            }
        }

        Toggle("解压后在访达中显示", isOn: $store.revealAfter)
            .toggleStyle(.checkbox)
            .font(.system(size: 11.5))
            .foregroundColor(Color(hex: 0x4A4A50))
            .padding(.top, 2)

        Spacer(minLength: 8)

        if store.isWorking {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(LocalizedStringKey(store.progressText))
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.sub)
            }
            .frame(width: 242, alignment: .leading)
            .padding(.bottom, 8)
        }

        Button {
            store.extract()
        } label: {
            Text(store.isWorking ? L("正在解压…") : (store.archiveEntries.isEmpty ? L("解压") : LF("解压（%@ 个条目）", String(store.archiveEntries.count))))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(PrimaryButtonStyle(height: 38, horizontal: 12, fontSize: 13))
        .disabled(store.archiveURL == nil || store.isWorking || store.isInspecting)
        .frame(width: 242)

        HStack(spacing: 5) {
            Image(systemName: "lock.fill").font(.system(size: 9.5))
            Text("内置 7-Zip 引擎 · 本机处理不上传")
                .font(.system(size: 10.5))
        }
        .foregroundColor(Color(hex: 0x9A9AA0))
        .frame(width: 242, alignment: .center)
        .padding(.top, 9)
    }

    private func abbreviatePath(_ url: URL) -> String {
        let home = NSHomeDirectory()
        let p = url.path
        if p == home { return "~" }
        if p.hasPrefix(home + "/") { return "~" + String(p.dropFirst(home.count)) }
        return p
    }

    // MARK: panels

    private func chooseFiles() {
        let p = NSOpenPanel()
        p.canChooseFiles = true
        p.canChooseDirectories = true
        p.allowsMultipleSelection = true
        p.allowsOtherFileTypes = true
        p.title = L("选择要压缩的文件或文件夹")
        p.prompt = L("添加")
        if p.runModal() == .OK, !p.urls.isEmpty {
            store.mode = .compress
            store.addItems(p.urls)
        }
    }

    private func chooseFolder() {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.allowsMultipleSelection = true
        p.canCreateDirectories = true
        p.title = L("选择文件夹")
        p.prompt = L("添加")
        if p.runModal() == .OK, !p.urls.isEmpty {
            store.mode = .compress
            store.addItems(p.urls)
        }
    }

    private func chooseArchive() {
        let p = NSOpenPanel()
        p.canChooseFiles = true
        p.canChooseDirectories = false
        p.allowsMultipleSelection = false
        p.allowsOtherFileTypes = true
        p.title = L("选择压缩包")
        p.prompt = L("打开")
        if p.runModal() == .OK, let u = p.url {
            store.mode = .extract
            store.selectArchive(u)
        }
    }

    private func chooseDest() {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.canCreateDirectories = true
        p.allowsMultipleSelection = false
        p.title = L("选择解压位置")
        p.prompt = L("选择")
        p.directoryURL = store.resolvedDestination().deletingLastPathComponent()
        if p.runModal() == .OK, let u = p.url {
            store.destination = u
        }
    }

    private func chooseOutputDir() {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.canCreateDirectories = true
        p.allowsMultipleSelection = false
        p.title = L("选择保存位置")
        p.prompt = L("选择")
        p.directoryURL = store.outputDir
        if p.runModal() == .OK, let u = p.url {
            store.outputDir = u
        }
    }

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(LocalizedStringKey(label))
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x86868B))
                .padding(.leading, 1)
            content()
        }
        .padding(.bottom, 13)
    }
}

struct ArchiveItemRow: View {
    let item: ArchiveItem
    let onRemove: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: item.isDirectory ? "folder.fill" : "doc.fill")
                .font(.system(size: 14))
                .foregroundColor(item.isDirectory ? Color(hex: 0xE8A23A) : Color(hex: 0x3F8CFF))
                .frame(width: 30, height: 30)
                .background(item.isDirectory ? Color(hex: 0xFFF3E3) : Color(hex: 0xEAF3FF),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Color(hex: 0x2C2C2E))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text((item.isDirectory ? L("文件夹") + " · " : "") + archiveSizeText(item.size))
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x8C8C92))
                    .monospacedDigit()
            }
            Spacer(minLength: 6)
            IconButton(systemName: "trash", tint: Color(hex: 0x7C7C84), help: L("移除")) { onRemove() }
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .frame(height: 52)
        .background(hover ? Color(hex: 0xFAFAFB) : Color.white)
        .onHover { hover = $0 }
    }
}

func archiveSizeText(_ n: Int64) -> String {
    if n < 1024 { return "\(n) B" }
    return formatBytes(n)
}
