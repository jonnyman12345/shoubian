import SwiftUI
import AppKit

struct RenameView: View {
    @ObservedObject var store: RenameStore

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
    }

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("批量重命名").font(.system(size: 19, weight: .semibold))
            Text("按前缀、序号、日期和替换规则批量修改文件名")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
            Spacer()
            ChipView(icon: "lock.fill", text: "本机操作 · 不改文件内容")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    private var leftArea: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button("添加文件…") { store.chooseFiles() }
                    .buttonStyle(PrimaryButtonStyle(height: 28, horizontal: 11, fontSize: 11.5))
                Button("添加文件夹…") { store.chooseFolder() }
                    .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 11.5))
                Button("清空") { store.clear() }
                    .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 11.5))
                    .disabled(store.items.isEmpty)
                Spacer()
                if store.conflictCount > 0 {
                    Text(LF("%@ 个重名冲突", String(store.conflictCount)))
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: 0xC0392B))
                }
                if !store.statusText.isEmpty {
                    Text(store.statusText).font(.system(size: 11.5)).foregroundColor(Theme.sub)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            Rectangle().fill(Theme.hairline).frame(height: 1)

            if store.items.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "pencil.and.outline")
                        .font(.system(size: 32))
                        .foregroundColor(Color(hex: 0x7C3AED))
                        .frame(width: 68, height: 68)
                        .background(Color(hex: 0xF1EBFF), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    Text("添加文件或把文件拖到这里").font(.system(size: 14, weight: .medium))
                    Text("右侧设置前缀、序号、日期、查找替换规则，预览无误后执行重命名")
                        .font(.system(size: 11.5)).foregroundColor(Theme.faint)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(store.items) { item in
                            itemRow(item)
                        }
                    }
                    .padding(16)
                }
            }
        }
    }

    private func itemRow(_ item: RenameItem) -> some View {
        HStack(spacing: 10) {
            Image(systemName: item.conflict ? "exclamationmark.triangle.fill" : (item.unchanged ? "minus.circle" : "arrow.right.circle.fill"))
                .font(.system(size: 13))
                .foregroundColor(item.conflict ? Color(hex: 0xC0392B) : (item.unchanged ? Color(hex: 0xB0B0B8) : Color(hex: 0x1B9E5A)))
                .frame(width: 18)
            Text(item.oldName)
                .font(.system(size: 12))
                .foregroundColor(Color(hex: 0x6E6E73))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "arrow.right").font(.system(size: 9)).foregroundColor(Color(hex: 0xC0C0C6))
            Text(item.newName)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(item.conflict ? Color(hex: 0xC0392B) : (item.unchanged ? Color(hex: 0x9A9AA0) : Color(hex: 0x1D1D1F)))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            IconButton(systemName: "xmark.circle.fill", size: 13.5, tint: Color(hex: 0xB8B8BF), help: L("移除")) {
                store.remove(item)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(item.conflict ? Color(hex: 0xFFF5F4) : Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(item.conflict ? Color(hex: 0xF3C8C2) : Color(hex: 0xEBEBEF), lineWidth: 1))
    }

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("前缀").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    TextField("例如：旅行_", text: $store.prefix)
                        .textFieldStyle(.roundedBorder)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("连接符").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    Picker("", selection: $store.separator) {
                        Text("下划线 _").tag("_")
                        Text("短横 -").tag("-")
                        Text("无").tag("")
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Toggle("添加序号", isOn: $store.useSequence)
                        .toggleStyle(.switch).controlSize(.small)
                        .font(.system(size: 12, weight: .semibold))
                    if store.useSequence {
                        HStack(spacing: 8) {
                            Text("起始").font(.system(size: 11)).foregroundColor(Theme.sub)
                            TextField("1", value: $store.seqStart, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 58)
                            Text("位数").font(.system(size: 11)).foregroundColor(Theme.sub)
                            Picker("", selection: $store.seqDigits) {
                                Text("2").tag(2)
                                Text("3").tag(3)
                                Text("4").tag(4)
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 100)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Toggle("添加日期", isOn: $store.useDate)
                        .toggleStyle(.switch).controlSize(.small)
                        .font(.system(size: 12, weight: .semibold))
                    if store.useDate {
                        Picker("", selection: $store.dateFormat) {
                            Text("20261222").tag("yyyyMMdd")
                            Text("2026-12-22").tag("yyyy-MM-dd")
                            Text("20261222-1730").tag("yyyyMMdd-HHmm")
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                        Picker("", selection: $store.dateFromFile) {
                            Text("文件修改时间").tag(true)
                            Text("今天").tag(false)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("查找替换").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    TextField("查找（原名中的文字）", text: $store.findText)
                        .textFieldStyle(.roundedBorder)
                    TextField("替换为（可留空）", text: $store.replaceText)
                        .textFieldStyle(.roundedBorder)
                }

                Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)

                Button(store.changeCount > 0 ? LF("执行重命名（%@ 个）", String(store.changeCount)) : "执行重命名") {
                    store.execute()
                }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: .infinity)
                .disabled(!store.canExecute)

                if !store.undoBatches.isEmpty {
                    Button(LF("撤销上次重命名（%@ 个）", String(store.undoCount))) {
                        store.undoLast()
                    }
                    .buttonStyle(GhostButtonStyle())
                    .frame(maxWidth: .infinity)
                }

                if store.conflictCount > 0 {
                    Text("目标文件名有冲突（重名或已存在），请调整前缀 / 替换规则后再执行。")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0xC0392B))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let err = store.errorMessage {
                    Text(err)
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0xC0392B))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("说明")
                    .font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                Text("命名顺序：前缀 + 原名（替换后） + 序号 + 日期，扩展名保持不变；仅修改文件名，不修改文件内容。执行后会清空列表，可点「撤销上次重命名」恢复。")
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0x7C7C84))
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 24)
        }
        .frame(width: 292)
        .background(Color(hex: 0xFAFAFB))
    }
}
