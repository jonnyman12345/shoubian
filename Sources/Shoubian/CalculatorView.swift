import SwiftUI
import AppKit

struct CalculatorView: View {
    @ObservedObject var store: CalculatorStore

    private let keyRows: [[String]] = [
        ["AC", "±", "%", "÷"],
        ["7", "8", "9", "×"],
        ["4", "5", "6", "−"],
        ["1", "2", "3", "+"],
        ["0", ".", "⌫", "="]
    ]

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
            Text("计算器").font(.system(size: 19, weight: .semibold))
            Text("基础四则运算 · 百分比 · 历史记录").font(.system(size: 12)).foregroundColor(Theme.sub)
            Spacer()
            ChipView(icon: "lock.fill", text: "本机计算 · 不联网")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    private var leftArea: some View {
        HStack {
            Spacer(minLength: 0)
            VStack(spacing: 14) {
                displayCard
                keypad
            }
            .frame(width: 380)
            .padding(.vertical, 22)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0xFAFAFB))
    }

    private var displayCard: some View {
        VStack(alignment: .trailing, spacing: 8) {
            Text(store.justEvaluated ? "结果" : "输入")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(Color(hex: 0x9A9AA0))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(store.input)
                .font(.system(size: 40, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(Color(hex: 0x1D1D1F))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity, alignment: .trailing)
            if let live = store.liveResult {
                Text("= \(live)")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Color(hex: 0x6E6E73))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else if let err = store.errorMessage {
                Text(err)
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0xC0392B))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                Text(store.justEvaluated ? L("按数字开始新的计算") : L("支持 + − × ÷、百分比与小数"))
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0xB0B0B6))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(18)
        .frame(height: 142)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color(hex: 0xE5E5EA), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.04), radius: 12, x: 0, y: 4)
    }

    private var keypad: some View {
        VStack(spacing: 10) {
            ForEach(Array(keyRows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 10) {
                    ForEach(row, id: \.self) { key in
                        calcButton(key)
                    }
                }
            }
        }
    }

    private func calcButton(_ key: String) -> some View {
        let isOperator = ["÷", "×", "−", "+"].contains(key)
        let isEquals = key == "="
        let isFunction = ["AC", "±", "%", "⌫"].contains(key)
        let bg: Color = isEquals ? Color(hex: 0x0071E3)
            : (isOperator ? Color(hex: 0xFFF0E0)
               : (isFunction ? Color(hex: 0xE9E9EE) : Color.white))
        let fg: Color = isEquals ? .white
            : (isOperator ? Color(hex: 0xC2600A)
               : (isFunction ? Color(hex: 0x3A3A3C) : Color(hex: 0x1D1D1F)))
        return Button {
            store.tap(key)
        } label: {
            Text(key == "⌫" ? "⌫" : key)
                .font(.system(size: isFunction ? 17 : 21, weight: isFunction ? .medium : .semibold, design: .rounded))
                .foregroundColor(fg)
                .frame(maxWidth: .infinity)
                .frame(height: 60)
                .background(bg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(isOperator || isEquals ? Color.clear : Color(hex: 0xE7E7EC), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.03), radius: 4, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(keyShortcut(key), modifiers: [])
        .help(key == "AC" ? "全部清除" : (key == "⌫" ? "退格" : (key == "±" ? "正负号" : (key == "%" ? "百分比" : (key == "=" ? "计算" : key)))))
    }

    private func keyShortcut(_ key: String) -> KeyEquivalent {
        switch key {
        case "AC": return KeyEquivalent("\u{1b}")
        case "⌫": return .delete
        case "×": return "*"
        case "÷": return "/"
        default: return KeyEquivalent(Character(key))
        }
    }

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("历史记录").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    Spacer()
                    if !store.history.isEmpty {
                        Button("清空") { store.clearHistory() }
                            .buttonStyle(.plain)
                            .font(.system(size: 11))
                            .foregroundColor(Color(hex: 0x9A9AA0))
                    }
                }
                if store.history.isEmpty {
                    Text("还没有计算记录。按「=」后会显示在这里。")
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: 0x9A9AA0))
                        .lineSpacing(3)
                } else {
                    VStack(spacing: 8) {
                        ForEach(store.history) { item in
                            Button {
                                store.input = item.result
                                store.justEvaluated = true
                                store.errorMessage = nil
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.expression)
                                        .font(.system(size: 11))
                                        .foregroundColor(Color(hex: 0x8A8A90))
                                        .lineLimit(1)
                                    Text("= \(item.result)")
                                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                                        .foregroundColor(Color(hex: 0x1D1D1F))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)

                VStack(alignment: .leading, spacing: 9) {
                    Text("使用说明").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    noteRow("支持加减乘除、小数、百分比和正负号；输入时下方会实时显示结果。")
                    noteRow("按「=」计算结果并加入历史记录；点击历史项可把结果填回输入框。")
                    noteRow("键盘可直接输入数字和运算符，Backspace 退格，Esc 清除。")
                    noteRow("全部计算在本机完成，不联网、不上传。")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 24)
        }
        .frame(width: 278)
        .background(Color(hex: 0xFAFAFB))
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
