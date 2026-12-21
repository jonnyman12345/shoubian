import SwiftUI
import AppKit

struct CurrencyView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: CurrencyStore

    private let timer = Timer.publish(every: 900, on: .main, in: .common).autoconnect()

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
        .onAppear {
            if store.autoRefresh && (store.isStale || store.rates.isEmpty) {
                store.refresh()
            }
        }
        .onReceive(timer) { _ in
            if store.autoRefresh && store.isStale && !store.isRefreshing {
                store.refresh()
            }
        }
        .alert("获取汇率失败", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("重试") { store.refresh() }
            Button("好", role: .cancel) { }
        } message: {
            Text(LocalizedStringKey(store.errorMessage ?? ""))
        }
    }

    // MARK: top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("全球货币换算").font(.system(size: 19, weight: .semibold))
            if store.updatedAt != nil {
                Text(LF("实时外汇牌价 · 更新于 %@ · %@ 种货币", store.updatedText, String(store.rates.count)))
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
            } else {
                Text("实时外汇牌价 · 输入金额选择币种即可换算")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
            }
            Spacer()
            ChipView(icon: "network", text: "联网获取实时汇率")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: left area

    private var leftArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                converterCard
                rateTableCard
                footnote
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 26)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var converterCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text("金额换算")
                    .font(.system(size: 14, weight: .semibold))
                if store.isRefreshing {
                    ProgressView().controlSize(.small)
                }
                Spacer()
                if store.isStale && !store.isRefreshing {
                    Text(LocalizedStringKey(store.updatedAt == nil ? "尚未获取牌价" : "牌价可能已过期"))
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0xC27C0A))
                }
            }

            // Amount input
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("金额")
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x8A8A90))
                    .frame(width: 34, alignment: .leading)
                TextField("输入金额", text: amountBinding)
                    .textFieldStyle(.plain)
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundColor(Theme.text)
                Text(CurrencyCatalog.symbol(store.fromCode))
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(Color(hex: 0x9A9AA0))
            }
            .padding(.horizontal, 14)
            .frame(height: 64)
            .background(Color(hex: 0xF7F9FC), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color(hex: 0xE6E9EF), lineWidth: 1))

            // From / swap / To
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("从")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0x8A8A90))
                    currencyPicker(selection: $store.fromCode)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    store.swapCurrencies()
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(Theme.accent)
                        .frame(width: 38, height: 38)
                        .background(Color(hex: 0xEAF3FF), in: Circle())
                        .overlay(Circle().stroke(Color(hex: 0xD3E7FF), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .help("交换换算方向")
                .padding(.bottom, 2)

                VStack(alignment: .leading, spacing: 6) {
                    Text("换成")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0x8A8A90))
                    currencyPicker(selection: $store.toCode)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Result
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("换算结果")
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: 0x8A8A90))
                    Spacer()
                    Text("\(CurrencyCatalog.flag(store.toCode)) \(store.toCode) \(CurrencyCatalog.name(store.toCode))")
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: 0x6E6E73))
                }
                if store.convertedValue != nil {
                    Text(store.resultText)
                        .font(.system(size: 34, weight: .bold))
                        .foregroundColor(Color(hex: 0x111113))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .textSelection(.enabled)
                } else {
                    Text(LocalizedStringKey(store.rates.isEmpty ? "正在获取牌价…" : "请输入有效金额"))
                        .font(.system(size: 22, weight: .medium))
                        .foregroundColor(store.rates.isEmpty ? Color(hex: 0x9A9AA0) : Color(hex: 0xC0392B))
                }
                HStack(spacing: 14) {
                    Text(store.rateLine)
                    Text("·")
                    Text(store.inverseRateLine)
                }
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x7C7C84))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: 0xF7F9FC), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

            // Quick amounts
            HStack(spacing: 8) {
                Text("快捷金额")
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0x8A8A90))
                ForEach([100.0, 1000.0, 10000.0, 100000.0], id: \.self) { v in
                    Button {
                        store.amountText = String(format: "%.0f", v)
                    } label: {
                        Text(shortAmount(v))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(Color(hex: 0x3D3D42))
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(Color(hex: 0xF4F4F6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 18)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE6E6EA), lineWidth: 1))
        .shadow(color: .black.opacity(0.03), radius: 3, x: 0, y: 1)
    }

    private var rateTableCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("实时外汇牌价")
                    .font(.system(size: 14, weight: .semibold))
                Text("1 \(store.fromCode) = ？")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.sub)
                Spacer()
                Text("点击一行即可设为换算目标")
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0xA0A0A6))
            }
            .padding(.horizontal, 16)
            .frame(height: 42)

            Rectangle().fill(Color(hex: 0xF0F0F3)).frame(height: 1)

            if store.rates.isEmpty {
                HStack {
                    Text("暂无牌价数据，点击右上角「刷新汇率」重试。")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.faint)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .frame(height: 80)
            } else {
                let targets = store.tableTargets
                ForEach(Array(targets.enumerated()), id: \.element) { idx, code in
                    Button {
                        store.setTarget(code)
                    } label: {
                        HStack(spacing: 10) {
                            Text(CurrencyCatalog.flag(code))
                                .font(.system(size: 16))
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(code)
                                    .font(.system(size: 12.5, weight: .semibold))
                                Text(CurrencyCatalog.name(code))
                                    .font(.system(size: 10.5))
                                    .foregroundColor(Color(hex: 0x8A8A90))
                            }
                            Spacer()
                            if let r = store.tableRate(code) {
                                Text("\(CurrencyCatalog.symbol(code)) \(store.formatRate(r))")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(Color(hex: 0x2C2C2E))
                                    .monospacedDigit()
                                Text(code)
                                    .font(.system(size: 11))
                                    .foregroundColor(Color(hex: 0x9A9AA0))
                                    .frame(width: 34, alignment: .leading)
                            } else {
                                Text("—")
                                    .font(.system(size: 12))
                                    .foregroundColor(Color(hex: 0xB0B0B6))
                            }
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .contentShape(Rectangle())
                        .background(store.toCode == code ? Color(hex: 0xF1F7FF) : Color.clear)
                    }
                    .buttonStyle(.plain)
                    if idx < targets.count - 1 {
                        Rectangle().fill(Color(hex: 0xF4F4F6)).frame(height: 1).padding(.leading, 50)
                    }
                }
            }
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE6E6EA), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.03), radius: 3, x: 0, y: 1)
    }

    private var footnote: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle").font(.system(size: 10.5))
            Text("汇率由 ExchangeRate-API 提供，通常每 24 小时更新一次；银行柜台 / 卡组织实际牌价可能包含点差，交易请以银行公布为准。")
                .font(.system(size: 11))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundColor(Color(hex: 0x9A9AA0))
    }

    // MARK: right rail

    private var rightRail: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("设置")
                .font(.system(size: 13, weight: .semibold))

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("显示小数位")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.sub)
                    Spacer()
                    Picker("", selection: $store.decimals) {
                        Text("2 位").tag(2)
                        Text("4 位").tag(4)
                        Text("6 位").tag(6)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 86)
                }
                Toggle(isOn: $store.autoRefresh) {
                    Text("自动刷新牌价")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.sub)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            Rectangle().fill(Color(hex: 0xEDEDF0)).frame(height: 1)

            VStack(alignment: .leading, spacing: 8) {
                Text("牌价信息")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(Color(hex: 0x6E6E73))
                infoRow("数据来源", "ExchangeRate-API")
                infoRow("更新时间", store.updatedAt == nil ? L("尚未获取") : store.updatedText)
                infoRow("覆盖货币", store.rates.isEmpty ? "—" : LF("%@ 种", String(store.rates.count)))
                infoRow("下次更新", nextUpdateText)
            }

            Button {
                store.refresh()
            } label: {
                HStack(spacing: 6) {
                    if store.isRefreshing {
                        ProgressView().controlSize(.small).tint(.white)
                    } else {
                        Image(systemName: "arrow.clockwise").font(.system(size: 11.5, weight: .semibold))
                    }
                    Text(LocalizedStringKey(store.isRefreshing ? "正在刷新…" : "刷新汇率"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle(height: 32, horizontal: 12, fontSize: 12.5))
            .disabled(store.isRefreshing)

            Text("换算结果仅供参考，不构成任何交易或投资建议。上次获取的汇率会缓存在本机，离线时仍可继续换算。")
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x9A9AA0))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .frame(width: 282)
        .background(Color(hex: 0xFAFAFB))
    }

    private var nextUpdateText: String {
        guard let next = store.nextUpdateAt else { return "—" }
        let f = DateFormatter()
        if isEnglishUI {
            f.locale = Locale(identifier: "en_US")
            f.dateFormat = "MMM d, HH:mm"
        } else {
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = "M月d日 HH:mm"
        }
        return f.string(from: next)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Text(LocalizedStringKey(label))
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x8A8A90))
            Spacer()
            Text(LocalizedStringKey(value))
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(Color(hex: 0x3D3D42))
        }
    }

    // MARK: helpers

    private var amountBinding: Binding<String> {
        Binding(get: { store.amountText }, set: { new in
            var seenDot = false
            var out = ""
            for ch in new {
                if ch.isNumber {
                    out.append(ch)
                } else if ch == "." || ch == "，" || ch == "," {
                    if ch == "." {
                        if seenDot { continue }
                        seenDot = true
                        out.append(".")
                    }
                }
            }
            if out.count > 15 { out = String(out.prefix(15)) }
            store.amountText = out
        })
    }

    private func currencyPicker(selection: Binding<String>) -> some View {
        Picker("", selection: selection) {
            Section("常用货币") {
                ForEach(CurrencyCatalog.popular.filter { store.rates[$0] != nil || store.rates.isEmpty }, id: \.self) { code in
                    Text(CurrencyCatalog.label(code)).tag(code)
                }
            }
            Section("全部货币") {
                ForEach(store.availableCodes.filter { !CurrencyCatalog.popular.contains($0) }, id: \.self) { code in
                    Text(CurrencyCatalog.label(code)).tag(code)
                }
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .controlSize(.large)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func shortAmount(_ v: Double) -> String {
        if v >= 10000 {
            let w = v / 10000
            if isEnglishUI {
                let k = w * 10
                return k == floor(k) ? String(format: "%.0fK", k) : String(format: "%.1fK", k)
            }
            return w == floor(w) ? String(format: "%.0f 万", w) : String(format: "%.1f 万", w)
        }
        return String(format: "%.0f", v)
    }
}
