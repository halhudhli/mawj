import QuartzCore
import SwiftUI

/// «مقياس الأداء»: frames per second and memory in a corner, to find what is slow.
@MainActor
@Observable
final class PerfSampler {
    static let shared = PerfSampler()
    private(set) var fps = 0
    private(set) var memoryMB = 0
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var frames = 0
    @ObservationIgnored private var since = CACurrentMediaTime()
    @ObservationIgnored private var users = 0

    func start() {
        users += 1
        guard link == nil else { return }
        let l = CADisplayLink(target: Ticker(self), selector: #selector(Ticker.tick))
        l.add(to: .main, forMode: .common)
        link = l
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 { link?.invalidate(); link = nil }
    }

    fileprivate func frame() {
        frames += 1
        let now = CACurrentMediaTime()
        if now - since >= 1 {
            fps = Int((Double(frames) / (now - since)).rounded())
            frames = 0
            since = now
            memoryMB = Self.footprint()
        }
    }

    private static func footprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return r == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : 0
    }

    private final class Ticker: NSObject {
        weak var owner: PerfSampler?
        init(_ o: PerfSampler) { owner = o }
        @objc func tick() { MainActor.assumeIsolated { owner?.frame() } }
    }
}

struct PerfMeter: View {
    @State private var s = PerfSampler.shared

    var body: some View {
        HStack(spacing: 8) {
            Text("\(s.fps) إطار/ث").foregroundStyle(s.fps >= 55 ? .green : (s.fps >= 40 ? .yellow : .red))
            Text("\(s.memoryMB) م.ب").foregroundStyle(.white)
        }
        .font(.system(size: 11, weight: .bold)).monospacedDigit()
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(.black.opacity(0.65), in: Capsule())
        .allowsHitTesting(false)
        .onAppear { s.start() }
        .onDisappear { s.stop() }
    }
}
