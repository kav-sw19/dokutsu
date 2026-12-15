import Foundation

public struct LyricLine: Equatable {
    public var time: TimeInterval
    public var text: String
    public init(time: TimeInterval, text: String) { self.time = time; self.text = text }
}

public enum LRC {
    /// Parses LRC ("[mm:ss.xx] text"). A line may carry several timestamps; metadata tags ([ar:…]) are skipped.
    public static func parse(_ lrc: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        let stamp = try! NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]"#)
        for raw in lrc.split(whereSeparator: \.isNewline) {
            let line = String(raw)
            let matches = stamp.matches(in: line, range: NSRange(line.startIndex..., in: line))
            guard let last = matches.last, let end = Range(last.range, in: line) else { continue }
            let text = line[end.upperBound...].trimmingCharacters(in: .whitespaces)
            for m in matches {
                func group(_ i: Int) -> String? { Range(m.range(at: i), in: line).map { String(line[$0]) } }
                guard let min = group(1).flatMap(Double.init), let sec = group(2).flatMap(Double.init) else { continue }
                var frac = 0.0
                if let f = group(3) { frac = (Double(f) ?? 0) / pow(10, Double(f.count)) }
                lines.append(LyricLine(time: min * 60 + sec + frac, text: text))
            }
        }
        return lines.sorted { $0.time < $1.time }
    }

    /// Index of the line being sung at `time`, or nil before the first line.
    public static func index(in lines: [LyricLine], at time: TimeInterval) -> Int? {
        var lo = 0, hi = lines.count - 1, found: Int?
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].time <= time { found = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return found
    }
}
