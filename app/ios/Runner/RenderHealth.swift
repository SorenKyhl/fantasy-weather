import Foundation
import Metal
import QuartzCore

/// Only app-defined categories leave the device. Never forward Metal's
/// localizedDescription, encoder debug strings, file paths or trace ids.
struct RenderFault: Error {
    let reason: String
    let stage: String
    let code: Int
    let simulated: Bool

    init(_ reason: String, _ stage: String, code: Int = 0, simulated: Bool = false) {
        self.reason = reason
        self.stage = stage
        self.code = code
        self.simulated = simulated
    }

    init(_ buffer: MTLCommandBuffer, stage: String) {
        let error = buffer.error as NSError?
        let info = error?.userInfo[MTLCommandBufferEncoderInfoErrorKey] as? [MTLCommandBufferEncoderInfo]
        let faulted = info?.first { $0.errorState == .faulted }
        let label = faulted?.label ?? ""
        let pass = Self.passes.contains(label) ? label : stage
        self.init("command_error",pass,code: error?.code ?? 0)
    }

    static let passes: Set<String> = [
        "atmosphere", "scenery", "surface", "surface_cast", "bloom", "composite", "markers",
        "masked_markers", "weather", "tiles", "clouds", "goes", "cloud_mips", "texture_upload"
    ]

    var properties: [String:Any] {
        ["reason":reason,"pass":stage,"gpu_code":code,"simulated":simulated]
    }
}

/// A separate instance belongs to each renderer. The only cross-thread
/// state on the normal draw path is a timestamp and a first-frame callback.
final class RenderHealth {
    static let timeout = 2.0
    private let lock = NSLock()
    private var fault: RenderFault?
    private var lastFrame: Double?
    private var success: (() -> Void)?
    private var report: ((RenderFault) -> Void)?

    func observe(error: @escaping (RenderFault) -> Void, firstFrame: (() -> Void)?) {
        lock.lock()
        report = error
        success = firstFrame
        lock.unlock()
    }

    func active(_ visible: Bool, now: Double = CACurrentMediaTime()) {
        lock.lock()
        if !visible { lastFrame = nil }
        else if lastFrame == nil { lastFrame = now }
        lock.unlock()
    }

    func completed(now: Double = CACurrentMediaTime()) {
        lock.lock()
        guard fault == nil else { lock.unlock(); return }
        if lastFrame != nil { lastFrame = now }
        let first = success
        success = nil
        lock.unlock()
        first?()
    }

    /// The link may never produce an update after a lost drawable. A run
    /// loop timer independent of the link detects even a missing completion.
    func check(now: Double = CACurrentMediaTime(), simulated: Bool = false) {
        lock.lock()
        guard let lastFrame, now-lastFrame >= Self.timeout else { lock.unlock(); return }
        failLocked(RenderFault("no_frame","display",simulated: simulated))
    }

    func failed(_ problem: RenderFault) {
        lock.lock()
        failLocked(problem)
    }

    private func failLocked(_ problem: RenderFault) {
        guard fault == nil else { lock.unlock(); return }
        fault = problem
        let handle = report
        lock.unlock()
        handle?(problem)
    }

    /// Synchronous waits are restricted to asset workers and startup.
    func finish(_ cmd: MTLCommandBuffer, stage: String) throws {
        lock.lock()
        let previous = fault
        lock.unlock()
        if let previous { throw previous }
        let done = DispatchSemaphore(value: 0)
        cmd.addCompletedHandler { _ in done.signal() }
        cmd.commit()
        // A lost callback must not strand the uploader or the next
        // renderer on a worker that can no longer make progress.
        guard done.wait(timeout: .now()+5) == .success else {
            let problem = RenderFault("no_frame",stage)
            failed(problem)
            throw problem
        }
        if cmd.status != .completed || cmd.error != nil {
            let problem = RenderFault(cmd,stage: stage)
            failed(problem)
            throw problem
        }
    }

    static func command(on queue: MTLCommandQueue, stage: String) -> MTLCommandBuffer? {
        let descriptor = MTLCommandBufferDescriptor()
        descriptor.errorOptions = .encoderExecutionStatus
        let command = queue.makeCommandBuffer(descriptor: descriptor)
        command?.label = stage
        return command
    }
}

/// Keep a bad device or an unrecoverable pipeline from creating a hot loop.
/// A stable interval or a new foreground session gives it another chance.
struct RecoveryBudget {
    private var attempts = [Double]()
    mutating func next(at now: Double) -> Int {
        attempts.removeAll { now-$0 >= 30 }
        return attempts.count+1
    }

    mutating func take(at now: Double) -> Int? {
        _ = next(at: now)
        guard attempts.count < 2 else { return nil }
        attempts.append(now)
        return attempts.count
    }
}
