import SwiftUI
import AppKit

struct ZlibView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: ZlibStore
    @FocusState private var searchFocused: Bool
    @FocusState private var loginFocus: LoginField?
    @State private var showLogin = false

    private enum LoginField { case domain, email, password }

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
        .onAppear { store.start() }
        .onChange(of: store.profile != nil) { _, loggedIn in
            if loggedIn { showLogin = false }
        }
        .onChange(of: store.lastDownloadedPath) { _, path in
            guard let path, !path.isEmpty else { return }
            let name = store.lastDownloadedName ?? (path as NSString).lastPathComponent
            app.addRecent(path: path, name: name, tool: "ebook", detail: L("电子书"))
        }
    }

    // MARK: top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("电子书").font(.system(size: 19, weight: .semibold))
            Text("搜索 Z-Library 电子书，一键下载到本机")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
            Spacer()
            ChipView(icon: "book.closed", text: "可先搜索 · 下载需登录")
            ChipView(icon: "internaldrive", text: "下载文件保存在本机")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: left area

    @ViewBuilder
    private var leftArea: some View {
        if store.binaryMissing {
            missingView
        } else if showLogin && store.profile == nil {
            loginView
        } else {
            searchArea
        }
    }

    private var missingView: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 30))
                .foregroundColor(Color(hex: 0xD9830B))
            Text("未找到内置的 zlib 组件").font(.system(size: 15, weight: .semibold))
            Text("请重新安装手边，或执行 brew install heartleo/tap/zlib-cli 后重启手边。")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
                .multilineTextAlignment(.center)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: login

    private var loginView: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Button {
                        showLogin = false
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left").font(.system(size: 10, weight: .semibold))
                            Text("返回搜索").font(.system(size: 11.5, weight: .medium))
                        }
                        .foregroundColor(Theme.sub)
                        .padding(.horizontal, 9)
                        .frame(height: 26)
                        .background(Color(hex: 0xF4F4F6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.horizontal, 26)
                .padding(.top, 12)
                VStack(spacing: 10) {
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 22))
                        .foregroundColor(.white)
                        .frame(width: 52, height: 52)
                        .background(
                            LinearGradient(colors: [Color(hex: 0xF0B27A), Color(hex: 0xC2703A)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                    Text("登录 Z-Library").font(.system(size: 18, weight: .semibold))
                    Text("使用自己的 Z-Library 账号登录，登录状态会保存在本机，之后搜索和下载无需重复登录。")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.sub)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                        .frame(maxWidth: 400)
                }
                .padding(.top, 28)

                VStack(alignment: .leading, spacing: 12) {
                    fieldLabel("登录域名")
                    HStack(spacing: 8) {
                        TextField("https://z-lib.gd", text: $store.loginDomain)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .focused($loginFocus, equals: .domain)
                            .padding(.horizontal, 10)
                            .frame(height: 34)
                            .background(Theme.fieldBG, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE1E1E5), lineWidth: 1))
                        if !store.domains.isEmpty {
                            Menu {
                                ForEach(store.domains) { d in
                                    Button(d.name) { store.loginDomain = d.name }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    if store.isLoadingDomains {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Image(systemName: "dot.radiowaves.left.and.right")
                                    }
                                    Text("可用域名")
                                }
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 10)
                                .frame(height: 34)
                                .background(Color(hex: 0xF3F3F5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE1E1E5), lineWidth: 1))
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                        }
                    }
                    if store.isLoadingDomains && store.loginDomain.isEmpty {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text("正在检测可用域名…").font(.system(size: 11)).foregroundColor(Theme.sub)
                        }
                    } else {
                        Text("不确定填哪个时，点右侧「可用域名」检测当前可访问的地址。")
                            .font(.system(size: 11))
                            .foregroundColor(Theme.faint)
                    }

                    fieldLabel("邮箱")
                    TextField("Z-Library 注册邮箱", text: $store.loginEmail)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .focused($loginFocus, equals: .email)
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .background(Theme.fieldBG, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE1E1E5), lineWidth: 1))

                    fieldLabel("密码")
                    SecureField("Z-Library 密码", text: $store.loginPassword)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .focused($loginFocus, equals: .password)
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .background(Theme.fieldBG, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE1E1E5), lineWidth: 1))
                        .onSubmit { submitLogin() }

                    if let err = store.loginError, !err.isEmpty {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "exclamationmark.circle.fill").font(.system(size: 12))
                            Text(err).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundColor(Color(hex: 0xC0392B))
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(hex: 0xFFF1F0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    HStack(spacing: 10) {
                        Button {
                            submitLogin()
                        } label: {
                            HStack(spacing: 6) {
                                if store.isLoggingIn { ProgressView().controlSize(.mini).tint(.white) }
                                Text(store.isLoggingIn ? "正在登录…" : "登录")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle(height: 36))
                        .disabled(store.isLoggingIn)
                    }

                    Text("密码只在本次登录时交给内置 zlib 命令行，不会保存在手边；登录会话保存在本机 ~/.config/zlib。如登录提示授权失败，可改用终端运行 zlib login --cookies 导入浏览器 cookies。")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.faint)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 420)
                .padding(22)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE6E6EA), lineWidth: 1))
                .shadow(color: .black.opacity(0.04), radius: 12, x: 0, y: 4)
                .padding(.bottom, 26)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func fieldLabel(_ s: String) -> some View {
        Text(s).font(.system(size: 12, weight: .medium)).foregroundColor(Color(hex: 0x3D3D42))
    }

    private func submitLogin() {
        Task { await store.login() }
    }

    // MARK: search area

    private var searchArea: some View {
        VStack(spacing: 0) {
            VStack(spacing: 9) {
                searchBar
                filterBar
                yearBar
            }
            .padding(.horizontal, 26)
            .padding(.top, 16)
            .padding(.bottom, 14)
            if let d = store.downloadError, !d.isEmpty {
                errorBanner(d)
                    .padding(.horizontal, 26)
                    .padding(.bottom, 10)
            }
            if let path = store.lastDownloadedPath, !path.isEmpty {
                downloadedBanner(path)
                    .padding(.horizontal, 26)
                    .padding(.bottom, 10)
            }
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollView {
                Group {
                    if store.isSearching && store.results.isEmpty {
                        VStack(spacing: 10) {
                            ProgressView().controlSize(.small)
                            Text("正在搜索…").font(.system(size: 12)).foregroundColor(Theme.sub)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 80)
                    } else if let err = store.errorMessage, !err.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle").font(.system(size: 26)).foregroundColor(Color(hex: 0xD9830B))
                            Text(err).font(.system(size: 12.5)).foregroundColor(Theme.sub).multilineTextAlignment(.center)
                            Button("重试") { Task { await store.search() } }
                                .buttonStyle(GhostButtonStyle())
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 70)
                        .padding(.horizontal, 40)
                    } else if store.results.isEmpty {
                        emptyResults
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(store.results) { book in
                                bookRow(book)
                                Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 26)
                            }
                            pagination
                        }
                    }
                }
                .padding(.bottom, 22)
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(searchFocused ? Color(hex: 0xC2703A) : Theme.sub)
                TextField(store.searchPlaceholder, text: $store.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($searchFocused)
                    .onSubmit { Task { await store.search() } }
                if !store.query.isEmpty {
                    IconButton(systemName: "xmark.circle.fill", size: 12, tint: Color(hex: 0xB4B4BA), help: L("清空")) {
                        store.query = ""
                    }
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 36)
            .background(Theme.fieldBG, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color(hex: 0xE3E3E7), lineWidth: 1))

            Button {
                Task { await store.search() }
            } label: {
                HStack(spacing: 6) {
                    if store.isSearching { ProgressView().controlSize(.mini).tint(.white) }
                    Text("搜索")
                }
                .frame(width: 66)
            }
            .buttonStyle(PrimaryButtonStyle(height: 36))
            .disabled(store.isSearching)
        }
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            Picker("", selection: $store.searchType) {
                ForEach(ZlibSearchType.allCases) { t in
                    Text(t.title).tag(t)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 114)
            .onChange(of: store.searchType) { _, _ in
                store.scheduleSearch()
            }

            if store.searchType == .book {
                Menu {
                    ForEach(ZlibFormat.allCases) { f in
                        Toggle(f.title, isOn: Binding(
                            get: { store.formats.contains(f) },
                            set: { on in if on != store.formats.contains(f) { store.toggleFormat(f) } }
                        ))
                    }
                } label: {
                    filterChipLabel(L("格式"), store.formats.isEmpty ? L("全部") : (store.formats.count == 1 ? ZlibFormat.allCases.first(where: { store.formats.contains($0) })!.title : LF("%@ 项", String(store.formats.count))))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            Menu {
                ForEach(ZlibLanguage.allCases) { l in
                    Toggle(l.title, isOn: Binding(
                        get: { store.languages.contains(l) },
                        set: { on in if on != store.languages.contains(l) { store.toggleLanguage(l) } }
                    ))
                }
            } label: {
                filterChipLabel(L("语言"), store.languages.isEmpty ? L("全部") : (store.languages.count == 1 ? ZlibLanguage.allCases.first(where: { store.languages.contains($0) })!.title : LF("%@ 项", String(store.languages.count))))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Menu {
                ForEach(ZlibSort.allCases) { s in
                    Button {
                        if store.sort != s {
                            store.sort = s
                            store.scheduleSearch()
                        }
                    } label: {
                        if store.sort == s {
                            Label(s.title, systemImage: "checkmark")
                        } else {
                            Text(s.title)
                        }
                    }
                }
            } label: {
                filterChipLabel(L("排序"), store.sort == .defaultOrder ? L("默认") : store.sort.title)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Button {
                store.exactMatch.toggle()
                store.scheduleSearch()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: store.exactMatch ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 11, weight: .medium))
                    Text("精确匹配").font(.system(size: 11.5, weight: .medium))
                }
                .foregroundColor(store.exactMatch ? Color(hex: 0x8A5A2B) : Color(hex: 0x55555A))
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(store.exactMatch ? Color(hex: 0xFFF2E3) : Color(hex: 0xF7F7F8), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(store.exactMatch ? Color(hex: 0xE8C49E) : Color(hex: 0xE4E4E8), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help(L("只返回与输入完全匹配的结果"))

            if store.activeFilterCount > 0 {
                Button("重置") {
                    store.resetFilters()
                    store.scheduleSearch()
                }
                .buttonStyle(GhostButtonStyle(height: 28, horizontal: 9, fontSize: 11.5))
                .help(L("清除格式、语言、年份、排序与精确匹配条件"))
            }
            Spacer(minLength: 0)
        }
        .frame(height: 30)
    }

    private var yearBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "calendar")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Theme.sub)
            Text("出版年份").font(.system(size: 11.5)).foregroundColor(Theme.sub)
            yearField("起始", text: $store.fromYear)
            Text("至").font(.system(size: 11.5)).foregroundColor(Theme.faint)
            yearField("截止", text: $store.toYear)
            Button("应用") {
                Task { await store.search() }
            }
            .buttonStyle(GhostButtonStyle(height: 28, horizontal: 9, fontSize: 11.5))
            .disabled(store.isSearching)
            Text("四位年份，如 2010；留空表示不限").font(.system(size: 10.5)).foregroundColor(Theme.faint)
            Spacer(minLength: 0)
        }
        .frame(height: 28)
    }

    private func yearField(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .font(.system(size: 11.5))
            .multilineTextAlignment(.center)
            .frame(width: 60, height: 28)
            .background(Theme.fieldBG, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color(hex: 0xE4E4E8), lineWidth: 1))
            .onSubmit { Task { await store.search() } }
    }

    private func filterChipLabel(_ title: String, _ value: String) -> some View {
        Text("\(title)：\(value)")
            .font(.system(size: 11.5, weight: .medium))
            .foregroundColor(Color(hex: 0x55555A))
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(Color(hex: 0xF7F7F8), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color(hex: 0xE4E4E8), lineWidth: 1))
    }

    private var emptyResults: some View {
        VStack(spacing: 12) {
            Image(systemName: "books.vertical")
                .font(.system(size: 30))
                .foregroundColor(Color(hex: 0xB8B8BE))
            Text(store.hasSearched ? "没有找到相关书籍" : "搜索 Z-Library")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color(hex: 0x55555A))
            Text(store.hasSearched ? "换一个关键词，或切换为全部格式再试。" : "输入书名、作者或 ISBN，查看格式与文件大小后一键下载。")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 70)
    }

    private func errorBanner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "exclamationmark.circle.fill").font(.system(size: 12))
            Text(text).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .foregroundColor(Color(hex: 0xC0392B))
        .padding(10)
        .background(Color(hex: 0xFFF1F0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func downloadedBanner(_ path: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundColor(Theme.green)
            VStack(alignment: .leading, spacing: 1) {
                Text("下载完成").font(.system(size: 12, weight: .medium)).foregroundColor(Color(hex: 0x1F5F3F))
                Text(store.abbreviate(path)).font(.system(size: 11)).foregroundColor(Theme.sub).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Button("在访达中显示") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            }
            .buttonStyle(GhostButtonStyle(height: 26, horizontal: 9, fontSize: 11.5))
        }
        .padding(9)
        .background(Color(hex: 0xECF9F1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xC9EBD7), lineWidth: 1))
    }

    private func bookRow(_ book: ZlibBook) -> some View {
        HStack(alignment: .top, spacing: 12) {
            coverView(book)
            VStack(alignment: .leading, spacing: 4) {
                Text(book.name)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(Theme.text)
                    .lineLimit(2)
                    .textSelection(.enabled)
                Text(book.metaText)
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.sub)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if !book.extText.isEmpty { tag(book.extText, color: Color(hex: 0x8A5A2B), bg: Color(hex: 0xFFF2E3)) }
                    if let s = book.size, !s.isEmpty { tag(s, color: Color(hex: 0x55555A), bg: Color(hex: 0xF2F2F4)) }
                    if let lang = book.language, !lang.isEmpty { tag(lang, color: Color(hex: 0x55555A), bg: Color(hex: 0xF2F2F4)) }
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 5) {
                if store.downloadingID == book.id {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text(store.downloadProgressText.isEmpty ? "下载中…" : LF("下载中 %@", store.downloadProgressText))
                            .font(.system(size: 11.5))
                            .foregroundColor(Theme.sub)
                    }
                    .frame(height: 28)
                } else {
                    Button("下载") {
                        if store.profile == nil {
                            showLogin = true
                        } else {
                            Task { await store.download(book) }
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle(height: 28, horizontal: 12, fontSize: 12))
                    .disabled(store.downloadingID != nil)
                }
            }
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 12)
    }

    private func coverView(_ book: ZlibBook) -> some View {
        Group {
            if let s = book.cover, let u = URL(string: s) {
                AsyncImage(url: u) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().aspectRatio(contentMode: .fill)
                    default:
                        coverPlaceholder
                    }
                }
            } else {
                coverPlaceholder
            }
        }
        .frame(width: 46, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(Color(hex: 0xE2E2E6), lineWidth: 1))
    }

    private var coverPlaceholder: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0xF6E8D8), Color(hex: 0xEBD3B7)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "book.closed.fill").font(.system(size: 16)).foregroundColor(Color(hex: 0xB98A5E))
        }
    }

    private func tag(_ text: String, color: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .medium))
            .foregroundColor(color)
            .padding(.horizontal, 6)
            .frame(height: 18)
            .background(bg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    private var pagination: some View {
        HStack(spacing: 10) {
            Button("上一页") { Task { await store.previousPage() } }
                .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 12))
                .disabled(store.page <= 1 || store.isSearching)
            Text(store.totalLabel.isEmpty ? LF("第 %@ / %@ 页", String(store.page), String(store.totalPages)) : store.totalLabel)
                .font(.system(size: 11.5))
                .foregroundColor(Theme.sub)
            Button("下一页") { Task { await store.nextPage() } }
                .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 12))
                .disabled(store.page >= store.totalPages || store.isSearching)
            Spacer()
        }
        .padding(.horizontal, 26)
        .padding(.top, 12)
    }

    // MARK: right rail

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                accountCard
                folderCard
                infoCard
            }
            .padding(18)
        }
        .frame(width: 292)
        .background(Theme.railBG)
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("账户").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x3D3D42))
            if let p = store.profile {
                HStack(spacing: 8) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 24))
                        .foregroundColor(Color(hex: 0xC2703A))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(p.name?.isEmpty == false ? p.name! : L("已登录"))
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                        if let e = p.email, !e.isEmpty {
                            Text(e).font(.system(size: 11)).foregroundColor(Theme.sub).lineLimit(1).truncationMode(.middle)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.quotaText).font(.system(size: 12)).foregroundColor(Color(hex: 0x55555A))
                    if p.premium == true {
                        Text("Premium").font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(Color(hex: 0x8A5A2B))
                            .padding(.horizontal, 6).frame(height: 18)
                            .background(Color(hex: 0xFFF2E3), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                }
                Button("退出登录") { Task { await store.logout() } }
                    .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 11.5))
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "person.crop.circle").font(.system(size: 16)).foregroundColor(Theme.faint)
                    Text("尚未登录").font(.system(size: 12)).foregroundColor(Theme.sub)
                }
                Text("现在就可以搜索书目；下载电子书前需要登录自己的 Z-Library 账号，登录状态只保存在本机。")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.faint)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                Button("登录 Z-Library") { showLogin = true }
                    .buttonStyle(PrimaryButtonStyle(height: 28, horizontal: 11, fontSize: 11.5))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE6E6EA), lineWidth: 1))
    }

    private var folderCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("下载位置").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x3D3D42))
            Text(store.abbreviate(store.downloadDirPath))
                .font(.system(size: 11.5))
                .foregroundColor(Theme.sub)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
            HStack(spacing: 8) {
                Button("更换文件夹") { store.chooseDownloadDir() }
                Button("打开") {
                    let dir = URL(fileURLWithPath: store.downloadDirPath)
                    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(dir)
                }
            }
            .buttonStyle(GhostButtonStyle(height: 26, horizontal: 9, fontSize: 11.5))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE6E6EA), lineWidth: 1))
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("说明").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x3D3D42))
            Text("由内置 zlib 命令行提供搜索与下载，需要自己的 Z-Library 账号；会话与配置文件位于 ~/.config/zlib，下载的电子书只保存在本机。")
                .font(.system(size: 11))
                .foregroundColor(Theme.sub)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
            Text("下载内容仅供个人学习使用，请遵守所在地区法律与版权规定。")
                .font(.system(size: 10.5))
                .foregroundColor(Theme.faint)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE6E6EA), lineWidth: 1))
    }
}
