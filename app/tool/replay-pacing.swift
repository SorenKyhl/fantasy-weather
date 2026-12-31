import Foundation

/// Evaluate the actual rate decision on a recorded prefix. No interpolation
/// beyond a different decision, no synthetic frame times. See automatic-quality.md.
@main struct ReplayPacing {
    struct Sample {
        let draw: Double
        let gpu: Double?
    }

    // The original draw records do not contain the position in GPUWindow
    // or the exact instant the completion handler ran. Try all eight
    // alignments and report the last input draw, never an invented callback.
    static func change(_ run:[Sample], phase:Int, preheated:Bool) -> Double? {
        var policy = FramePacing(heat:.fair,lowPower:false)
        if preheated {
            // Short control runs sometimes begin during motion. Remove
            // the launch grace period for this stricter sensitivity test.
            for _ in 0..<8 { policy.observe(milliseconds:6) }
        }
        let window = GPUWindow()
        var skip = phase
        for sample in run {
            guard let ms = sample.gpu else { continue }
            if skip > 0 { skip -= 1; continue }
            guard let average = window.add(ms,hz:120) else { continue }
            policy.observe(milliseconds:average,requestedHz:120,at:sample.draw)
            if policy.rate(maximum:120,interacting:true) < 120 { return sample.draw }
        }
        return nil
    }

    enum Invalid: Error { case arguments, fields, sample }

    static func main() throws {
        let args = Array(CommandLine.arguments.dropFirst())
        let control = args.first == "--fair-control"
        let paths = Array(args.dropFirst(control ? 1 : 0))
        guard !paths.isEmpty else { throw Invalid.arguments }
        for path in paths {
            let text = try String(contentsOfFile:path,encoding:.utf8)
            let lines = text.split(whereSeparator:{ $0.isNewline })
            let header = lines.first?.split(separator:",") ?? []
            guard let hz = header.firstIndex(of:"hz"), let thermal = header.firstIndex(of:"thermal"),
                  let draw = header.firstIndex(of:"draw_us"), let gpu = header.firstIndex(of:"gpu_us")
            else { throw Invalid.fields }
            var run = [Sample]()
            func report() {
                defer { run.removeAll(keepingCapacity:true) }
                guard let first = run.first, let last = run.last else { return }
                let changes = (0..<8).compactMap { change(run,phase:$0,preheated:control) }
                func stamp(_ t: Double?) -> String {
                    t.map { String(format:"%.3f",$0) } ?? "–"
                }
                let missed = run.first { $0.gpu == nil }
                print(URL(fileURLWithPath:path).lastPathComponent,
                      stamp(first.draw),stamp(last.draw),"\(changes.count)/8",
                      stamp(changes.min()),stamp(changes.max()),stamp(missed?.draw))
            }
            for line in lines.dropFirst() {
                let fields = line.split(separator:",",omittingEmptySubsequences:false)
                guard fields.count == header.count, let time = Double(fields[draw]) else { throw Invalid.sample }
                guard fields[hz] == "120", control || fields[thermal] == "fair" else { report(); continue }
                let ms = Double(fields[gpu]).map { $0/1000 }
                run.append(Sample(draw:time/1e6,gpu:ms))
            }
            report()
        }
    }
}
