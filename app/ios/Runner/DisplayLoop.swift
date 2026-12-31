import Foundation
import QuartzCore

protocol ClockSource: AnyObject {
    var isPaused: Bool { get set }
    func request(_ fps: Int)
    func invalidate()
}

extension CADisplayLink: ClockSource {
    func request(_ fps: Int) {
        preferredFramesPerSecond = fps
    }
}

@available(iOS 17.0, *)
extension CAMetalDisplayLink: ClockSource {
    func request(_ fps: Int) {
        let frequency = Float(fps)
        preferredFrameRateRange = CAFrameRateRange(minimum: min(60,frequency),
                                                     maximum: frequency, preferred: frequency)
    }
}

/// CAMetalDisplayLink invalidation is not idempotent on iOS 27.2.
/// Release ownership first, including when an old callback is queued.
struct DisplayClock {
    private(set) var current: ClockSource?

    mutating func install(_ link: ClockSource) {
        precondition(current == nil)
        current = link
    }

    mutating func invalidate() {
        let retiring = current
        current = nil
        retiring?.invalidate()
    }
}

/// Keep display ticks independent of UIKit event dispatch. Every camera
/// operation, drawable submission and texture swap runs on this run loop.
final class DisplayLoop: NSObject {
    private let gate = NSLock()
    private var runLoop: CFRunLoop?
    private var waiting = [() -> Void]()
    private var closed = false
    private var clock = DisplayClock()
    private var link: ClockSource? { clock.current }
    private var draw: (() -> Void)?
    private var wakeup: Timer?
    private var pulse: Timer?
    var checkHealth: (() -> Void)?
    private var fingerDown = false
    private var receivedMotion = false
    private var pending = false
    private(set) var callback = 0.0
    private(set) var target = 0.0
    private(set) var presentation = 0.0
    private(set) var drawable: CAMetalDrawable?
    private(set) var source = "CADisplayLink"

    private func makeClock(_ layer: CAMetalLayer) -> ClockSource {
        // Hardware paces Metal drawables directly. The simulator paced
        // CADisplayLink more evenly in the same 16-second camera test.
        #if targetEnvironment(simulator)
        let preferred = "display"
        #else
        let preferred = "metal"
        #endif
        let selected = ProcessInfo.processInfo.environment["GLOBE_CLOCK"] ?? preferred
        if #available(iOS 17.0, *), selected == "metal" {
            let display = CAMetalDisplayLink(metalLayer: layer)
            display.isPaused = true
            display.preferredFrameLatency = 1
            display.delegate = self
            display.request(rate)
            display.add(to: .current, forMode: .common)
            source = "CAMetalDisplayLink"
            return display
        }
        let display = CADisplayLink(target: self, selector: #selector(frame(_:)))
        display.request(rate)
        display.isPaused = true
        display.add(to: .current, forMode: .common)
        return display
    }

    func start(layer: CAMetalLayer, draw: @escaping () -> Void) {
        let thread = Thread { [self] in
            self.draw = draw
            clock.install(makeClock(layer))
            let monitor = Timer(fire: .distantFuture,interval: 0.5,repeats: true) { [weak self] _ in
                self?.checkHealth?()
            }
            pulse = monitor
            RunLoop.current.add(monitor,forMode: .common)
            // A paused link can temporarily remove the last run loop source.
            let wake = Timer(fire: .distantFuture, interval: 3600, repeats: true) { [weak self] _ in
                guard let self, self.link?.isPaused == false else { return }
                self.render()
            }
            wakeup = wake
            RunLoop.current.add(wake, forMode: .default)
            gate.lock()
            let loop = CFRunLoopGetCurrent()!
            runLoop = loop
            for task in waiting { CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue, task) }
            waiting.removeAll()
            gate.unlock()
            CFRunLoopRun()
            clock.invalidate()
            monitor.invalidate()
            pulse = nil
            checkHealth = nil
            wake.invalidate()
            wakeup = nil
            drawable = nil
            self.draw = nil
            gate.lock()
            runLoop = nil
            gate.unlock()
        }
        thread.name = "Globe display"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    func post(_ task: @escaping () -> Void) {
        gate.lock()
        defer { gate.unlock() }
        guard !closed else { return }
        let work = { autoreleasepool(invoking: task) }
        if let runLoop {
            CFRunLoopPerformBlock(runLoop, CFRunLoopMode.defaultMode.rawValue, work)
            CFRunLoopWakeUp(runLoop)
        } else {
            waiting.append(work)
        }
    }

    func stop() {
        gate.lock()
        defer { gate.unlock() }
        guard !closed else { return }
        closed = true
        let stop = { CFRunLoopStop(CFRunLoopGetCurrent()) }
        if let runLoop {
            CFRunLoopPerformBlock(runLoop, CFRunLoopMode.defaultMode.rawValue, stop)
            CFRunLoopWakeUp(runLoop)
        } else {
            waiting = [stop]
        }
    }

    // Called only on this thread.
    var rate = 60 {
        didSet { if oldValue != rate { link?.request(rate) } }
    }

    private(set) var simulatedStall = false
    func loseClockForStudy() {
        // Stop only the source. The independent timer must still run.
        simulatedStall = true
        link?.isPaused = true
    }

    func retireClock() {
        simulatedStall = false
        pause(true)
        clock.invalidate()
    }

    func renewClock(_ layer: CAMetalLayer) {
        simulatedStall = false
        clock.install(makeClock(layer))
    }

    func pause(_ paused: Bool) {
        if !simulatedStall && link?.isPaused != paused {
            pulse?.fireDate = paused ? .distantFuture : Date(timeIntervalSinceNow: 0.5)
            link?.isPaused = paused
        }
        if paused {
            fingerDown = false
            drawable = nil
            pending = false
            receivedMotion = false
            wakeup?.fireDate = .distantFuture
        }
    }

    // A display tick can precede UIKit's movement event for the same
    // refresh. Take that event as soon as it arrives, with a bounded fallback
    // so that stalled event dispatch never holds up the camera.
    func input(held: Bool, moved: Bool) {
        fingerDown = held
        receivedMotion = receivedMotion || moved
        if pending && (receivedMotion || !held) { render() }
    }

    private func render() {
        pending = false
        receivedMotion = false
        wakeup?.fireDate = .distantFuture
        autoreleasepool { draw?() }
        drawable = nil
    }

    @objc private func frame(_ display: CADisplayLink) {
        guard display === link, !display.isPaused else { return }
        schedule(deadline: display.targetTimestamp, presentation: display.targetTimestamp, output: nil)
    }

    fileprivate func schedule(deadline: Double, presentation: Double, output: CAMetalDrawable?) {
        callback = CACurrentMediaTime()
        target = deadline
        self.presentation = presentation
        drawable = output
        if fingerDown && !receivedMotion {
            let period = 1 / Double(max(rate,1))
            let wait = min(0.36*period, deadline-callback-0.0015, presentation-callback-0.60*period)
            if wait > 0.0002 {
                pending = true
                wakeup?.fireDate = Date(timeIntervalSinceNow: wait)
                return
            }
        }
        render()
    }
}

@available(iOS 17.0, *)
extension DisplayLoop: CAMetalDisplayLinkDelegate {
    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        guard link === self.link, !link.isPaused else { return }
        schedule(deadline: update.targetTimestamp, presentation: update.targetPresentationTimestamp,
                 output: update.drawable)
    }
}
