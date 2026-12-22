import Foundation
import SwiftUI
import AppKit

struct ColorSample: Identifiable, Equatable {
    let id = UUID()
    let hex: String
    let r: Int
    let g: Int
    let b: Int
    let date = Date()
    var rgbText: String { "\(r), \(g), \(b)" }
}

@MainActor
final class ColorPickerStore: ObservableObject {
    @Published var current: ColorSample?
    @Published var history: [ColorSample] = []
    @Published var statusText = ""
    private var sampler: NSColorSampler?

    func pick() {
        statusText = L("把鼠标移到要取色的位置，单击取色；按 Esc 取消")
        let s = NSColorSampler()
        sampler = s
        s.show { [weak self] color in
            DispatchQueue.main.async {
                guard let self else { return }
                self.sampler = nil
                if let color {
                    self.record(color)
                } else {
                    self.statusText = L("已取消取色")
                }
            }
        }
    }

    func record(_ color: NSColor) {
        let c = color.usingColorSpace(.sRGB) ?? color.usingColorSpace(.deviceRGB) ?? color
        let r = max(0, min(255, Int(round(c.redComponent * 255))))
        let g = max(0, min(255, Int(round(c.greenComponent * 255))))
        let b = max(0, min(255, Int(round(c.blueComponent * 255))))
        let hex = String(format: "#%02X%02X%02X", r, g, b)
        let sample = ColorSample(hex: hex, r: r, g: g, b: b)
        current = sample
        history.removeAll { $0.hex == hex }
        history.insert(sample, at: 0)
        if history.count > 18 { history = Array(history.prefix(18)) }
        statusText = LF("已取色 · %@", hex)
    }

    func copyHex() {
        guard let c = current else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(c.hex, forType: .string)
        statusText = LF("已复制 HEX：%@", c.hex)
    }

    func copyRGB() {
        guard let c = current else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(c.rgbText, forType: .string)
        statusText = LF("已复制 RGB：%@", c.rgbText)
    }

    func select(_ s: ColorSample) {
        current = s
        statusText = LF("已取色 · %@", s.hex)
    }

    func makeSwatch(_ s: ColorSample) -> NSColor {
        NSColor(srgbRed: CGFloat(s.r) / 255, green: CGFloat(s.g) / 255, blue: CGFloat(s.b) / 255, alpha: 1)
    }
}
