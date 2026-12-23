import SwiftUI
import AppKit

struct SystemOptimizeView: View {
    @ObservedObject var store: SystemOptimizeStore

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
        .onAppear { store.scanIfNeeded() }
        .sheet(isPresented: $store.showConfirm) { OptimizeConfirmView(store: store) }
        .sheet(isPresented: $store.showResult) { OptimizeResultView(store: store) }
    }

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("系统优化").font(.system(size: 19, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
            Spacer()
            ChipView(icon: "lock.fill", text: "本机扫描 · 不自动删除")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    private var subtitle: String {
        if store.isScanning { return L("正在扫描系统数据…") }
        if store.isCleaning { return L("正在清理…") }
        if let d = store.lastScanDate {
            return LF("上次扫描 %@ · 共 %@ 项", SystemFormat.time(d), String(store.items.count))
        }
        return L("尚未扫描")
    }

    private var leftArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                summaryRow
                if let err = store.errorMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundColor(Color(hex: 0xC27C0A))
                        Text(err).font(.system(size: 11.5)).foregroundColor(Color(hex: 0x8A5A0A))
                        Spacer()
                    }
                    .padding(10)
                    .background(Color(hex: 0xFFF8E8), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                filterBar
                if store.isScanning {
                    scanningCard
                } else if store.filteredItems.isEmpty {
                    emptyCard
                } else {
                    ForEach(store.categories, id: \.name) { group in
                        categorySection(group.name, group.items)
                    }
                }
                footnote
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 26)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var summaryRow: some View {
        HStack(spacing: 12) {
            summaryTile(L("扫描总量"), SystemFormat.storage(UInt64(max(0, store.totalBytes))), "internaldrive", [Color(hex: 0x8D9EFF), Color(hex: 0x4F5BD5)])
            summaryTile(L("可安全释放"), SystemFormat.storage(UInt64(max(0, store.safeBytes))), "checkmark.shield", [Color(hex: 0x5AD08A), Color(hex: 0x1B9E5A)])
            summaryTile(L("需确认"), SystemFormat.storage(UInt64(max(0, store.reviewBytes))), "exclamationmark.triangle", [Color(hex: 0xF6B85C), Color(hex: 0xD97706)])
        }
    }

    private func summaryTile(_ title: String, _ value: String, _ icon: String, _ colors: [Color]) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.white)
                .frame(width: 30, height: 30)
                .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(title)).font(.system(size: 11)).foregroundColor(Theme.sub)
                Text(value).font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
    }

    private var filterBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(OptimizeFilter.allCases) { f in
                    Button {
                        store.filter = f
                    } label: {
                        Text(LocalizedStringKey(f.title))
                            .font(.system(size: 11.5, weight: store.filter == f ? .semibold : .regular))
                            .foregroundColor(store.filter == f ? .white : Color(hex: 0x55555A))
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(store.filter == f ? Color(hex: 0x2563EB) : Color(hex: 0xF1F1F4), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundColor(Color(hex: 0x9A9AA0))
                TextField("搜索项目或路径", text: $store.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 10)
            .frame(width: 210, height: 28)
            .background(Color(hex: 0xF5F5F7), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private var scanningCard: some View {
        VStack(spacing: 12) {
            ProgressView().controlSize(.small)
            Text("正在扫描系统数据与缓存…").font(.system(size: 13)).foregroundColor(Theme.sub)
            Text("会统计应用缓存、日志、开发工具与包管理器缓存、应用数据等占用；扫描只读取文件大小，不修改文件。")
                .font(.system(size: 11)).foregroundColor(Theme.faint).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 46)
        .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
    }

    private var emptyCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle").font(.system(size: 28)).foregroundColor(Color(hex: 0x1B9E5A))
            Text(L("没有可显示的清理项目")).font(.system(size: 14, weight: .medium))
            Text(L("可能已清理完，或当前筛选/搜索没有匹配项。")).font(.system(size: 11.5)).foregroundColor(Theme.sub)
            Button("重新扫描") { store.scan() }.buttonStyle(PrimaryButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
    }

    private func categorySection(_ name: String, _ items: [OptimizeItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(LocalizedStringKey(name)).font(.system(size: 13, weight: .semibold)).foregroundColor(Color(hex: 0x2C2C2E))
                Text(String(items.count)).font(.system(size: 10.5)).foregroundColor(Color(hex: 0x9A9AA0))
                Spacer()
                Text(SystemFormat.storage(UInt64(max(0, items.reduce(0) { $0 + $1.size })))).font(.system(size: 11)).foregroundColor(Theme.sub)
            }
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    optimizeRow(item)
                    if idx < items.count - 1 {
                        Rectangle().fill(Color(hex: 0xF0F0F3)).frame(height: 1).padding(.leading, 42)
                    }
                }
            }
            .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
        }
    }

    private func optimizeRow(_ item: OptimizeItem) -> some View {
        let isSelected = store.selected.contains(item.id)
        return HStack(alignment: .top, spacing: 10) {
            Button {
                store.toggle(item)
            } label: {
                Image(systemName: isSelected ? "checkmark.square.fill" : (item.selectable ? "square" : "minus.square"))
                    .font(.system(size: 15))
                    .foregroundColor(item.selectable ? (isSelected ? Color(hex: 0x2563EB) : Color(hex: 0xA7A7B0)) : Color(hex: 0xD0D0D6))
            }
            .buttonStyle(.plain)
            .disabled(!item.selectable)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(item.title)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(Color(hex: 0x2C2C2E))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    safetyBadge(item.safety)
                    Spacer(minLength: 6)
                    Text(SystemFormat.storage(UInt64(max(0, item.size))))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Color(hex: 0x3A3A3C))
                }
                Text(LocalizedStringKey(item.detail))
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x8A8A90))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(item.displayPath)
                    .font(.system(size: 10))
                    .foregroundColor(Color(hex: 0xB0B0B6))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                if item.action == .manual && !item.command.isEmpty {
                    Text(item.command)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(Color(hex: 0x6B7280))
                        .lineLimit(2)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(isSelected ? Color(hex: 0xF3F8FF) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { store.toggle(item) }
    }

    private func safetyBadge(_ s: OptimizeSafety) -> some View {
        let color: Color
        let bg: Color
        switch s {
        case .safe: color = Color(hex: 0x18794E); bg = Color(hex: 0xE8F7EF)
        case .review: color = Color(hex: 0xB45309); bg = Color(hex: 0xFFF3E0)
        case .manual: color = Color(hex: 0x5B6472); bg = Color(hex: 0xEEF1F5)
        }
        return Text(LocalizedStringKey(s.title))
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(bg, in: Capsule())
    }

    private var footnote: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle").font(.system(size: 10))
            Text("需确认项会先移到废纸篓，清空废纸篓后才真正释放磁盘空间；安全项直接删除后应用会自动重建。")
                .font(.system(size: 11))
            Spacer()
        }
        .foregroundColor(Color(hex: 0x9A9AA0))
        .padding(.top, 2)
    }

    // MARK: right rail

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 9) {
                    Text("清理操作").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    Button(store.isScanning ? "扫描中…" : "重新扫描") { store.scan() }
                        .buttonStyle(PrimaryButtonStyle())
                        .frame(maxWidth: .infinity)
                        .disabled(store.isScanning || store.isCleaning)
                    Button("选择安全项") { store.selectAllSafe() }
                        .buttonStyle(GhostButtonStyle())
                        .frame(maxWidth: .infinity)
                        .disabled(store.isScanning || store.isCleaning || store.items.isEmpty)
                    Button("清空选择") { store.clearSelection() }
                        .buttonStyle(GhostButtonStyle())
                        .frame(maxWidth: .infinity)
                        .disabled(store.selected.isEmpty || store.isCleaning)
                    Button(store.selectedItems.isEmpty ? "清理选中项" : LF("清理选中项（%@ 项）", String(store.selectedItems.count))) {
                        store.requestCleanup()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(maxWidth: .infinity)
                    .disabled(store.selectedItems.isEmpty || store.isCleaning || store.isScanning)
                    if !store.selectedItems.isEmpty {
                        Text(LF("已选 %@ · %@", String(store.selectedItems.count), SystemFormat.storage(UInt64(max(0, store.selectedBytes)))))
                            .font(.system(size: 11)).foregroundColor(Theme.sub)
                    }
                    if store.isCleaning {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("正在清理…").font(.system(size: 11.5)).foregroundColor(Theme.sub)
                        }
                    }
                }

                Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)

                VStack(alignment: .leading, spacing: 8) {
                    Text("扫描概览").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    statLine("项目总数", String(store.items.count))
                    statLine("安全项", String(store.items.filter { $0.safety == .safe }.count))
                    statLine("需确认", String(store.items.filter { $0.safety == .review }.count))
                    statLine("手动项", String(store.items.filter { $0.safety == .manual }.count))
                    statLine("上次扫描", store.lastScanDate.map { SystemFormat.time($0) } ?? "—")
                    if store.lastSafeFreed > 0 || store.lastTrashed > 0 {
                        statLine("上次安全释放", SystemFormat.storage(UInt64(max(0, store.lastSafeFreed))))
                        statLine("上次移入废纸篓", SystemFormat.storage(UInt64(max(0, store.lastTrashed))))
                    }
                }

                Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)

                VStack(alignment: .leading, spacing: 9) {
                    Text("使用说明").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    noteRow("只扫描常见系统数据：应用缓存、日志、Xcode/包管理器缓存、应用数据、虚拟化与模型缓存；不扫描个人文档、照片和聊天记录。")
                    noteRow("安全项删除后可自动重建；需确认项移到废纸篓，清空废纸篓后才释放空间。")
                    noteRow("手动项只显示处理命令，不在 App 内执行；Docker、模拟器等请确认后再清理。")
                    noteRow("清理前请关闭正在进行的 Xcode 构建、下载或模型运行。扫描与清理均在本机完成，不上传。")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 24)
        }
        .frame(width: 278)
        .background(Color(hex: 0xFAFAFB))
    }

    private func statLine(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(LocalizedStringKey(title)).font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
            Spacer()
            Text(value).font(.system(size: 11, weight: .medium)).foregroundColor(Color(hex: 0x3A3A3C)).lineLimit(1)
        }
    }

    private func noteRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Circle().fill(Color(hex: 0xB3B3BA)).frame(width: 3.5, height: 3.5).padding(.top, 5)
            Text(LocalizedStringKey(text))
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x7C7C84))
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct OptimizeConfirmView: View {
    @ObservedObject var store: SystemOptimizeStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: 0xD97706))
                VStack(alignment: .leading, spacing: 2) {
                    Text(LF("确认清理 %@ 项？", String(store.pendingItems.count)))
                        .font(.system(size: 16, weight: .semibold))
                    Text(LF("共 %@；安全项直接删除，需确认项移到废纸篓。", SystemFormat.storage(UInt64(max(0, store.pendingItems.reduce(0) { $0 + $1.size })))))
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.sub)
                }
                Spacer()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(store.pendingItems) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(item.title).font(.system(size: 12.5, weight: .medium))
                                Text(LocalizedStringKey(item.safety.title))
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundColor(item.action == .trash ? Color(hex: 0xB45309) : Color(hex: 0x18794E))
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background((item.action == .trash ? Color(hex: 0xFFF3E0) : Color(hex: 0xE8F7EF)), in: Capsule())
                                Spacer()
                                Text(SystemFormat.storage(UInt64(max(0, item.size))))
                                    .font(.system(size: 11.5, weight: .medium)).monospacedDigit()
                            }
                            Text(item.displayPath).font(.system(size: 10)).foregroundColor(Color(hex: 0x9A9AA0)).lineLimit(1).truncationMode(.middle)
                            Text(item.command)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(Color(hex: 0x6B7280))
                                .lineLimit(2)
                                .textSelection(.enabled)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xECECF0), lineWidth: 1))
                    }
                }
            }
            .frame(maxHeight: 330)

            HStack {
                Text("确认后将按上方命令执行，删除操作不可撤销（需确认项可在废纸篓中恢复）")
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x9A9AA0))
                Spacer()
                Button("取消") { store.showConfirm = false }
                    .buttonStyle(GhostButtonStyle())
                Button("确认清理") { store.performCleanup() }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(22)
        .frame(width: 640, height: 520)
        .background(Color.white)
    }
}

struct OptimizeResultView: View {
    @ObservedObject var store: SystemOptimizeStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(Color(hex: 0x1B9E5A))
                VStack(alignment: .leading, spacing: 2) {
                    Text("清理完成").font(.system(size: 16, weight: .semibold))
                    if let r = store.cleanupResult {
                        Text(LF("安全项释放 %@；移到废纸篓 %@", SystemFormat.storage(UInt64(max(0, r.safeBytes))), SystemFormat.storage(UInt64(max(0, r.trashBytes)))))
                            .font(.system(size: 11.5)).foregroundColor(Theme.sub)
                    }
                }
                Spacer()
            }
            if let r = store.cleanupResult {
                if !r.errors.isEmpty {
                    Text(LF("有 %@ 项未能处理：", String(r.errors.count)))
                        .font(.system(size: 11.5, weight: .medium)).foregroundColor(Color(hex: 0xC0392B))
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(r.errors, id: \.self) { e in
                                Text(e).font(.system(size: 11)).foregroundColor(Color(hex: 0xC0392B)).textSelection(.enabled)
                            }
                        }
                    }
                    .frame(maxHeight: 100)
                }
                Text("执行记录").font(.system(size: 11.5, weight: .medium)).foregroundColor(Color(hex: 0x55555A))
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(r.log, id: \.self) { line in
                            Text(line).font(.system(size: 10.5, design: .monospaced)).foregroundColor(Color(hex: 0x55555A)).textSelection(.enabled)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(10)
                .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            HStack {
                Spacer()
                Button("完成") { store.showResult = false }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(22)
        .frame(width: 600, height: 400)
        .background(Color.white)
    }
}
