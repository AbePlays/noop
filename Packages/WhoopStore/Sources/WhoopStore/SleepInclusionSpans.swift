import Foundation

/// Pure token logic for user-excluded detected sleep intervals. The rows remain in `sleepSession`;
/// the app layer persists these tokens outside the mirrored store schema and filters them from metrics.
public enum SleepInclusionSpans {
    public static func token(startTs: Int, endTs: Int) -> String { "\(startTs):\(endTs)" }

    public static func windows(from tokens: [String]) -> [(start: Int, end: Int)] {
        tokens.compactMap { token in
            let parts = token.split(separator: ":")
            guard parts.count == 2,
                  let start = Int(parts[0]),
                  let end = Int(parts[1]),
                  end > start else { return nil }
            return (start, end)
        }
    }

    /// Apply one staged choice, replacing any older span recorded under the same immutable session key.
    public static func settingIncluded(_ included: Bool, startTs: Int, endTs: Int,
                                      in tokens: [String]) -> [String] {
        guard endTs > startTs else { return tokens }
        let updated = tokens.filter { existing in
            guard let start = Int(existing.split(separator: ":").first ?? "") else { return true }
            return start != startTs
        }
        guard !included else { return updated }
        return updated + [token(startTs: startTs, endTs: endTs)]
    }

    /// Stored rows use their immutable detected start as identity, even if a later stage refresh changes
    /// the row's end time.
    public static func isExcluded(startTs: Int, windows: [(start: Int, end: Int)]) -> Bool {
        windows.contains { $0.start == startTs }
    }

    /// A newly detected copy can move slightly; suppress it when it overlaps the excluded stored span.
    public static func overlapsExcluded(startTs: Int, endTs: Int,
                                        windows: [(start: Int, end: Int)]) -> Bool {
        windows.contains { startTs < $0.end && $0.start < endTs }
    }
}
