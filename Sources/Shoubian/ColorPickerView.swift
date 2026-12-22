import SwiftUI
import AppKit

struct ColorPickerView: View {
    @ObservedObject var store: ColorPickerStore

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
            Text("屏幕取色").font(.system(size: 19, weight: .semibold))
            Text("把鼠标移到屏幕任意位置取色，复制 HEX / RGB")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
            Spacer()
            ChipView(icon: "eyedropper", text: "系统取色 · 不改屏幕")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    private var currentColor: Color {
        guard let c = store.current else { return Color(hex: 0xE9E9EE) }
        return Color(.sRGB, red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255, opacity: 1)
    }

    private var leftArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(spacing: 16) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(store.current == nil ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xF0F0F4), Color(hex: 0xE4E4EA)], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(currentColor))
                        .frame(height: 156)
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(hex: 0xE3E3E8), lineWidth: 1))
                        .overlay {
                            if store.current == nil {
                                VStack(spacing: 8) {
                                    Image(systemName: "eyedropper").font(.system(size: 26)).foregroundColor(Color(hex: 0x9A9AA2))
                                    Text("还没取色").font(.system(size: 13, weight: .medium)).foregroundColor(Color(hex: 0x7C7C84))
                                }
                            }
                        }
                    HStack(alignment: .firstTextBaseline, spacing: 18) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("HEX").font(.system(size: 10.5, weight: .semibold)).foregroundColor(Color(hex: 0x8A8A90)).tracking(0.6)
                            Text(store.current?.hex ?? "#------")
                                .font(.system(size: 30, weight: .semibold, design: .monospaced))
                                .foregroundColor(Color(hex: 0x1D1D1F))
                                .textSelection(.enabled)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("RGB").font(.system(size: 10.5, weight: .semibold)).foregroundColor(Color(hex: 0x8A8A90)).tracking(0.6)
                            Text(store.current?.rgbText ?? "—, —, —")
                                .font(.system(size: 20, weight: .medium, design: .monospaced))
                                .foregroundColor(Color(hex: 0x3D3D42))
                                .textSelection(.enabled)
                        }
                        Spacer()
                    }
                    HStack(spacing: 10) {
                        Button("开始屏幕取色") { store.pick() }
                            .buttonStyle(PrimaryButtonStyle())
                        Button("复制 HEX") { store.copyHex() }
                            .buttonStyle(GhostButtonStyle())
                            .disabled(store.current == nil)
                        Button("复制 RGB") { store.copyRGB() }
                            .buttonStyle(GhostButtonStyle())
                            .disabled(store.current == nil)
                        Spacer()
                    }
                    if !store.statusText.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "info.circle").font(.system(size: 10.5))
                            Text(store.statusText).font(.system(size: 11.5))
                            Spacer()
                        }
                        .foregroundColor(Theme.sub)
                    }
                }
                .padding(20)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.03), radius: 8, x: 0, y: 3)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("最近取色").font(.system(size: 12.5, weight: .semibold))
                        Text(LF("%@ 个颜色", String(store.history.count))).font(.system(size: 11)).foregroundColor(Theme.faint)
                        Spacer()
                    }
                    if store.history.isEmpty {
                        Text("取色后的颜色会显示在这里，点击可重新选中并复制。")
                            .font(.system(size: 11.5)).foregroundColor(Theme.faint)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 116), spacing: 10)], spacing: 10) {
                            ForEach(store.history) { s in
                                Button {
                                    store.select(s)
                                } label: {
                                    HStack(spacing: 8) {
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(Color(.sRGB, red: Double(s.r) / 255, green: Double(s.g) / 255, blue: Double(s.b) / 255, opacity: 1))
                                            .frame(width: 28, height: 28)
                                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.black.opacity(0.08), lineWidth: 1))
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(s.hex).font(.system(size: 11, weight: .medium, design: .monospaced))
                                            Text(s.rgbText).font(.system(size: 9.5)).foregroundColor(Theme.faint).lineLimit(1)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(8)
                                    .background(Color.white, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 26)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 9) {
                    Text("使用说明").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    note("点击「开始屏幕取色」后，鼠标移到屏幕任意位置即可预览颜色，单击确认取色。")
                    note("取色时按 Esc 可取消；不需要先切换窗口，系统取色器会覆盖在所有窗口之上。")
                    note("HEX 使用 sRGB 色彩空间、大写六位格式（如 #3B9CFF）；RGB 为 0–255。")
                    note("取色后可一键复制 HEX 或 RGB，最近 18 个颜色保存在本次运行中。")
                }
                Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)
                VStack(alignment: .leading, spacing: 9) {
                    Text("适用场景").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    note("UI / 平面设计取色、网页配色、从图片或视频画面中吸取颜色值。")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 24)
        }
        .frame(width: 278)
        .background(Color(hex: 0xFAFAFB))
    }

    private func note(_ s: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Circle().fill(Color(hex: 0xB3B3BA)).frame(width: 3.5, height: 3.5).padding(.top, 5)
            Text(LocalizedStringKey(s))
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x7C7C84))
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
