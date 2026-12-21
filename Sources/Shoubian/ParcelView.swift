import SwiftUI
import AppKit

struct ParcelView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: ParcelStore
    @FocusState private var searchFocused: Bool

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
        .onChange(of: store.result) { _, r in
            guard let r else { return }
            app.addRecent(path: "parcel://\(r.number)", name: r.number, tool: "parcel",
                          detail: "\(r.carrierName) · \(r.statusText)")
        }
        .onAppear { searchFocused = true }
    }

    // MARK: top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("快递查询").font(.system(size: 19, weight: .semibold))
            if let r = store.result {
                Text(LF("%@ · %@", L(r.carrierName), r.number))
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
                    .lineLimit(1)
            } else {
                Text("输入单号，自动识别快递公司并查看物流轨迹")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
            }
            Spacer()
            ChipView(icon: "globe", text: "联网查询 · 单号发送至快递100")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: left area

    private var leftArea: some View {
        VStack(spacing: 0) {
            searchBar
                .padding(.horizontal, 26)
                .padding(.top, 16)
                .padding(.bottom, 14)
            ScrollView {
                Group {
                    if let r = store.result {
                        resultView(r)
                    } else if store.isQuerying {
                        loadingView
                    } else if let e = store.errorMessage {
                        errorView(e)
                    } else {
                        emptyState
                    }
                }
                .padding(.horizontal, 26)
                .padding(.bottom, 22)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(searchFocused ? Color(hex: 0xD9830B) : Theme.sub)
                TextField("输入快递单号，如 SF1234567890123", text: $store.number)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($searchFocused)
                    .onSubmit { store.query() }
                if !store.number.isEmpty {
                    IconButton(systemName: "xmark.circle.fill", size: 12, tint: Color(hex: 0xB4B4BA), help: L("清空")) {
                        store.number = ""
                        store.clearResult()
                    }
                }
                Button("粘贴") { pasteFromClipboard() }
                    .buttonStyle(PlainLinkButtonStyle(fontSize: 11.5))
                    .help(L("从剪贴板粘贴单号"))
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(searchFocused ? Color(hex: 0xE8840B) : Color(hex: 0xE1E1E6),
                            lineWidth: searchFocused ? 1.5 : 1)
            )
            .shadow(color: .black.opacity(0.03), radius: 2, x: 0, y: 1)

            Button {
                store.query()
            } label: {
                HStack(spacing: 6) {
                    if store.isQuerying { ProgressView().controlSize(.small).tint(.white) }
                    Text(LocalizedStringKey(store.isQuerying ? "查询中…" : "查询"))
                }
                .frame(minWidth: 52)
            }
            .buttonStyle(PrimaryButtonStyle(height: 40, horizontal: 18, fontSize: 13))
            .disabled(store.isQuerying)
        }
    }

    private func pasteFromClipboard() {
        guard let raw = NSPasteboard.general.string(forType: .string) else { return }
        let cleaned = ParcelStore.normalize(raw)
        guard !cleaned.isEmpty else { return }
        store.number = cleaned
        store.clearResult()
        searchFocused = true
    }

    private var emptyState: some View {
        VStack(spacing: 11) {
            Image(systemName: "shippingbox")
                .font(.system(size: 36, weight: .light))
                .foregroundColor(Color(hex: 0xE8840B))
            Text("输入快递单号开始查询")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color(hex: 0x3C3C40))
            Text("支持顺丰、中通、圆通、申通、韵达、EMS、京东、极兔、德邦等国内快递，\n以及 DHL / UPS / FedEx / USPS 等国际快递")
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x8C8C92))
                .multilineTextAlignment(.center)
                .lineSpacing(2)
            Text("单号会发送至快递100 查询物流；查询记录仅保存在本机")
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0xA0A0A6))
                .padding(.top, 2)
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 52)
        .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(DashBorder(color: Color(hex: 0xE6D6C2), radius: 14))
        .padding(.top, 14)
    }

    private var loadingView: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text("正在查询物流轨迹…")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 26, weight: .light))
                .foregroundColor(Color(hex: 0xD9830B))
            Text(message)
                .font(.system(size: 12.5))
                .foregroundColor(Color(hex: 0x4A4A50))
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .frame(maxWidth: 460)
            Button("重试") { store.query() }
                .buttonStyle(GhostButtonStyle(height: 28, horizontal: 12, fontSize: 12))
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 1))
        .padding(.top, 14)
    }

    // MARK: result

    private func resultView(_ r: ParcelResult) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            headerCard(r)
            if r.events.isEmpty {
                Text("暂无物流轨迹，请稍后再查。")
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.sub)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                    .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(r.events.enumerated()), id: \.element.id) { idx, ev in
                        ParcelEventRow(event: ev, isLatest: idx == 0, isLast: idx == r.events.count - 1, color: r.statusColor)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 2)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 1))

                HStack(spacing: 8) {
                    Button("复制物流信息") { copySummary(r) }
                        .buttonStyle(PlainLinkButtonStyle(fontSize: 11.5))
                    Button("刷新查询") { store.query() }
                        .buttonStyle(PlainLinkButtonStyle(fontSize: 11.5))
                    Spacer()
                    Text(LF("共 %@ 条轨迹", String(r.events.count)))
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0x9A9AA0))
                }
                .padding(.horizontal, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 14)
    }

    private func headerCard(_ r: ParcelResult) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 18, weight: .regular))
                .foregroundColor(.white)
                .frame(width: 42, height: 42)
                .background(
                    LinearGradient(colors: [Color(hex: 0xFFC06A), Color(hex: 0xE8840B)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                )
                .shadow(color: Color(hex: 0xE8840B).opacity(0.25), radius: 6, x: 0, y: 3)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(LocalizedStringKey(r.carrierName))
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Text(LocalizedStringKey(r.statusText))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(r.statusColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(r.statusColor.opacity(0.12), in: Capsule())
                }
                HStack(spacing: 6) {
                    Text(r.number)
                        .font(.system(size: 12))
                        .foregroundColor(Theme.sub)
                        .monospaced()
                        .textSelection(.enabled)
                    Button {
                        copyToPasteboard(r.number)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10.5))
                    }
                    .buttonStyle(PlainLinkButtonStyle(fontSize: 11))
                    .help(L("复制单号"))
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text("最新动态")
                    .font(.system(size: 10.5))
                    .foregroundColor(Theme.faint)
                Text(shortTime(r.fetchedAt))
                    .font(.system(size: 10.5))
                    .foregroundColor(Theme.faint)
                    .monospacedDigit()
            }
        }
        .padding(16)
        .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 1))
    }

    private func shortTime(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm"
        return L("更新于") + " " + f.string(from: d)
    }

    private func copyToPasteboard(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
    }

    private func copySummary(_ r: ParcelResult) {
        var lines = ["\(r.carrierName) \(r.number) · \(r.statusText)"]
        for e in r.events {
            lines.append("\(e.time)  \(e.context)")
        }
        copyToPasteboard(lines.joined(separator: "\n"))
    }

    // MARK: right rail

    private var rightRail: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("查询设置")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Color(hex: 0x86868B))
                .padding(.bottom, 12)

            field("快递公司") {
                Picker("", selection: $store.carrier) {
                    ForEach(ParcelCarrier.all) { c in
                        Text(LocalizedStringKey(c.name)).tag(c)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 242, alignment: .leading)
                Text(store.carrier == .auto
                     ? L("自动识别：按单号前缀与规则匹配快递公司")
                     : LF("手动指定：%@", L(store.carrier.name)))
                    .font(.system(size: 10))
                    .foregroundColor(Color(hex: 0x8C8C92))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
            }

            field("手机号后四位（选填）") {
                TextField(LocalizedStringKey("顺丰 / 圆通等隐私面单需要收件人或寄件人手机尾号"), text: $store.phoneSuffix)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE1E1E6), lineWidth: 1))
                    .frame(width: 242)
            }

            field("备注名称（选填）") {
                TextField(LocalizedStringKey("例如：给家人的包裹"), text: $store.remark)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE1E1E6), lineWidth: 1))
                    .frame(width: 242)
            }

            Rectangle().fill(Color(hex: 0xEAEAEE)).frame(height: 1).padding(.bottom, 12)

            HStack {
                Text("最近查询")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(Color(hex: 0x86868B))
                Spacer()
                if !store.history.isEmpty {
                    Button("清空") { store.clearHistory() }
                        .buttonStyle(PlainLinkButtonStyle(fontSize: 11))
                }
            }
            .padding(.bottom, 6)

            if store.history.isEmpty {
                Text("暂无记录")
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0xB0B0B6))
                    .padding(.vertical, 4)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(store.history.prefix(10).enumerated()), id: \.element.id) { idx, item in
                            historyRow(item)
                            if idx < min(10, store.history.count) - 1 {
                                Rectangle().fill(Color(hex: 0xF0F0F3)).frame(height: 1)
                            }
                        }
                    }
                }
                .frame(maxHeight: 196)
            }

            Spacer(minLength: 8)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "globe").font(.system(size: 9.5))
                    Text(LocalizedStringKey("查询需联网 · 单号发送至快递100 / 极数本源"))
                        .font(.system(size: 10.5))
                }
                HStack(spacing: 5) {
                    Image(systemName: "lock.fill").font(.system(size: 9.5))
                    Text("历史记录只保存在本机")
                        .font(.system(size: 10.5))
                }
            }
            .foregroundColor(Color(hex: 0x9A9AA0))
            .frame(width: 242)
            .padding(.top, 8)
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 14)
        .frame(width: 278)
        .background(Color(hex: 0xFAFAFB))
    }

    private func historyRow(_ item: ParcelHistoryItem) -> some View {
        Button {
            store.requery(item)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.remark.isEmpty ? item.number : item.remark)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color(hex: 0x2C2C2E))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(item.status)
                        .font(.system(size: 10))
                        .foregroundColor(historyStatusColor(item.status))
                        .lineLimit(1)
                }
                HStack(spacing: 4) {
                    Text("\(item.carrierName) · \(item.number)")
                        .font(.system(size: 10.5))
                        .foregroundColor(Color(hex: 0x8C8C92))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 2)
                    Text(app.relativeTime(item.date))
                        .font(.system(size: 10))
                        .foregroundColor(Color(hex: 0xA5A5AB))
                }
            }
            .padding(.vertical, 7)
            .padding(.horizontal, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(LF("重新查询 %@", item.number))
    }

    private func historyStatusColor(_ s: String) -> Color {
        if s.contains("签收") { return Color(hex: 0x1E9E62) }
        if s.contains("派件") || s.contains("疑难") { return Color(hex: 0xD9830B) }
        if s.contains("退") || s.contains("拒") { return Color(hex: 0xD70015) }
        return Color(hex: 0x0B6FE0)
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

struct ParcelEventRow: View {
    let event: ParcelEvent
    let isLatest: Bool
    let isLast: Bool
    let color: Color

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 0) {
                ZStack {
                    if isLatest {
                        Circle().fill(color.opacity(0.16)).frame(width: 18, height: 18)
                    }
                    Circle()
                        .fill(isLatest ? color : Color(hex: 0xC6C6CC))
                        .frame(width: isLatest ? 8 : 6, height: isLatest ? 8 : 6)
                }
                .frame(width: 18, height: 18)
                if !isLast {
                    Rectangle()
                        .fill(Color(hex: 0xE6E6EA))
                        .frame(width: 1.5)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 18)

            VStack(alignment: .leading, spacing: 3) {
                Text(event.time)
                    .font(.system(size: 11))
                    .foregroundColor(isLatest ? color : Color(hex: 0x8C8C92))
                    .monospacedDigit()
                Text(event.context.isEmpty ? "—" : event.context)
                    .font(.system(size: 12.5, weight: isLatest ? .medium : .regular))
                    .foregroundColor(isLatest ? Color(hex: 0x1D1D1F) : Color(hex: 0x4A4A50))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)
                if !event.location.isEmpty {
                    Text(event.location)
                        .font(.system(size: 10.5))
                        .foregroundColor(Color(hex: 0xA0A0A6))
                }
            }
            .padding(.bottom, 16)
        }
    }
}
