import Foundation
import CoreVideo

/// 通过显示器刷新回调统计当前实际 FPS（类似 Stats 的 FPS 曲线）。
final class DisplayFPSMonitor {
    private var link: CVDisplayLink?
    private var frames = 0
    private var lastSample = Date()
    private let lock = NSLock()

    init() {
        var l: CVDisplayLink?
        guard CVDisplayLinkCreateWithActiveCGDisplays(&l) == kCVReturnSuccess, let l else { return }
        CVDisplayLinkSetOutputCallback(l, { _, _, _, _, _, ctx -> CVReturn in
            guard let ctx else { return kCVReturnSuccess }
            let monitor = Unmanaged<DisplayFPSMonitor>.fromOpaque(ctx).takeUnretainedValue()
            monitor.record()
            return kCVReturnSuccess
        }, Unmanaged.passUnretained(self).toOpaque())
        CVDisplayLinkStart(l)
        link = l
    }

    deinit {
        if let link { CVDisplayLinkStop(link) }
    }

    private func record() {
        lock.lock()
        frames += 1
        lock.unlock()
    }

    func sample() -> Double? {
        lock.lock()
        let now = Date()
        let dt = now.timeIntervalSince(lastSample)
        let count = frames
        if dt >= 0.5 {
            frames = 0
            lastSample = now
        }
        lock.unlock()
        guard dt >= 0.5, count > 0 else { return nil }
        return Double(count) / dt
    }
}
