import Foundation

/// Replay every active fair interval as one block. Use the original request
/// with each GPU completion. A 120 Hz cost cannot stand in for a 60 Hz draw.
/// No presentation times or frame counts are projected onto a different run.
@main struct ReplayPacing {
    enum Invalid: Error { case arguments, fields, sample, warmRate }

    struct Sample {
        let time: Double
        let hz: Int
        let gpu: Double?
    }

    static func check(_ run: [Sample], file: String) throws {
        guard let first = run.first, let last = run.last else { return }
        var policy = FramePacing(heat:.nominal,lowPower:false)
        let before = policy.rate(maximum:120,interacting:true)
        _ = policy.updatePower(heat:.fair,lowPower:false,at:first.time)
        let after = policy.rate(maximum:120,interacting:true)
        guard before == 120, after == 60 else { throw Invalid.warmRate }
        let window = GPUWindow()
        var previous = first.hz
        var changes = 0
        for sample in run {
            if sample.hz != previous { changes += 1 }
            previous = sample.hz
            if let ms = sample.gpu, let average = window.add(ms,hz:sample.hz) {
                policy.observe(milliseconds:average,requestedHz:sample.hz,at:sample.time)
            }
            guard !policy.boost, policy.rate(maximum:120,interacting:true) == 60 else {
                throw Invalid.warmRate
            }
        }
        let stamp = { (value:Double) in String(format:"%.3f",value) }
        print(file,stamp(first.time),stamp(last.time),run.count,"draws, recorded changes",changes,
              "in fair, policy",before,"->",after,"at entry, no retries")
    }

    static func main() throws {
        let args = Array(CommandLine.arguments.dropFirst())
        let control = args.first == "--fair-control"
        let paths = Array(args.dropFirst(control ? 1 : 0))
        guard !paths.isEmpty else { throw Invalid.arguments }
        for path in paths {
            let file = URL(fileURLWithPath:path).lastPathComponent
            let text = try String(contentsOfFile:path,encoding:.utf8)
            let lines = text.split(whereSeparator:{ $0.isNewline })
            let header = lines.first?.split(separator:",") ?? []
            guard let hz = header.firstIndex(of:"hz"), let thermal = header.firstIndex(of:"thermal"),
                  let draw = header.firstIndex(of:"draw_us"), let gpu = header.firstIndex(of:"gpu_us")
            else { throw Invalid.fields }
            var run = [Sample]()
            var checked = 0
            for line in lines.dropFirst() {
                let fields = line.split(separator:",",omittingEmptySubsequences:false)
                guard fields.count == header.count, let time = Double(fields[draw]), time.isFinite,
                      let rate = Int(fields[hz]) else { throw Invalid.sample }
                // The optional controls inject fair at each 120 Hz onset,
                // including the first frame after an idle period.
                guard control ? rate == 120 : (rate >= 60 && fields[thermal] == "fair") else {
                    if !run.isEmpty {
                        try check(run,file:file)
                        run.removeAll(keepingCapacity:true)
                    }
                    continue
                }
                let ms = Double(fields[gpu]).map { $0/1000 }
                run.append(Sample(time:time/1e6,hz:rate,gpu:ms))
                checked += 1
            }
            try check(run,file:file)
            if checked == 0 { print(file,"no applicable draws") }
        }
    }
}
