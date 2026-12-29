import Foundation

// MARK: - Four-entity Editorial × Swiss view-model schema
//
// Decouples presentation from NOOP's storage structs so upstream changes to
// WhoopStore / StrandAnalytics only ever touch EditorialDataStore.swift.

/// The five top-level tabs of the Editorial iPhone app (Today · Body · Sleep · Log · Archive).
enum EditorialTab: String, CaseIterable, Identifiable, Sendable {
    case today
    case body
    case sleep
    case log
    case archive

    var id: String { rawValue }

    var label: String {
        switch self {
        case .today: return "Today"
        case .body: return "Body"
        case .sleep: return "Sleep"
        case .log: return "Log"
        case .archive: return "Archive"
        }
    }
}

/// Rolling comparison window for the Archive index sheet and baseline bands.
enum EditorialWindow: Int, CaseIterable, Identifiable, Sendable {
    case d7 = 7
    case d14 = 14
    case d30 = 30

    var id: Int { rawValue }

    var label: String { "\(rawValue)D" }
}

/// Canonical physiological signals surfaced across Today, Body, and Archive.
enum SignalKey: String, CaseIterable, Identifiable, Sendable {
    case hrv
    case rhr
    case sleepDuration
    case respRate
    case skinTemp
    case strain

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hrv: return "HRV (RMSSD)"
        case .rhr: return "Resting HR"
        case .sleepDuration: return "Sleep duration"
        case .respRate: return "Resp. rate"
        case .skinTemp: return "Skin temp Δ"
        case .strain: return "Strain"
        }
    }

    var shortLabel: String {
        switch self {
        case .hrv: return "HRV RMSSD"
        case .rhr: return "Resting HR"
        case .sleepDuration: return "Sleep"
        case .respRate: return "Resp Rate"
        case .skinTemp: return "Skin Temp Δ"
        case .strain: return "Strain"
        }
    }

    var unit: String {
        switch self {
        case .hrv: return "ms"
        case .rhr: return "bpm"
        case .sleepDuration: return "h"
        case .respRate: return "/m"
        case .skinTemp: return "°C"
        case .strain: return ""
        }
    }

    /// True when higher values generally indicate stronger recovery.
    var higherIsBetter: Bool? {
        switch self {
        case .hrv, .sleepDuration: return true
        case .rhr, .respRate: return false
        case .skinTemp, .strain: return nil
        }
    }

    var explanation: String {
        switch self {
        case .hrv:
            return "Overnight RMSSD from R-R intervals. Above your median generally reflects stronger parasympathetic recovery."
        case .rhr:
            return "Lowest stable resting window during sleep. Lower than baseline typically signals less physiological strain."
        case .sleepDuration:
            return "Total time asleep across deep, light, and REM stages, excluding detected wake episodes."
        case .respRate:
            return "Breaths per minute derived from respiratory sinus arrhythmia during sleep. Usually stays tight to baseline."
        case .skinTemp:
            return "Deviation from your recent wrist temperature baseline. Elevated deltas can flag heat, stress, or illness."
        case .strain:
            return "Cardiovascular load accumulated during the day, scaled to your selected NOOP or WHOOP display axis."
        }
    }
}

/// Entity 1: One row per local day, ready for editorial rendering.
struct DaySummary: Identifiable, Equatable, Sendable {
    var id: String { dayKey }
    let dayKey: String             // YYYY-MM-DD
    let indexNumber: Int?          // Day-of-year index for "NO. 362"
    let shortDateLabel: String     // "Mon, Dec 28"
    let upperDateLabel: String     // "MON 28 DEC"
    let weekdayLabel: String       // "Monday"
    let recoveryPct: Int?
    let recoveryDelta7d: Int?
    let verdictLead: String        // "Ready to"
    let verdictEmphasis: String    // "push"
    let brief: String
    let strainDisplay: Double?
    let strainScaleMax: String     // "100" or "21"
    let sleep: SleepBreakdown?
    let signals: [SignalKey: SignalReading]
}

/// Compact sleep breakdown powering the hairline stage bar and legend.
struct SleepBreakdown: Equatable, Sendable {
    let totalMinutes: Double
    let efficiencyPct: Int?        // 0...100
    let deepMinutes: Double
    let lightMinutes: Double
    let remMinutes: Double
    let wakeMinutes: Double
    let onsetTimeLabel: String?    // "23:18"
    let wakeTimeLabel: String?     // "07:00"
    let timelineSlices: [StageSlice]

    var totalLabel: String { EditorialMath.formatDuration(minutes: totalMinutes) }
    var deepLabel: String { EditorialMath.formatShortDuration(minutes: deepMinutes) }
    var lightLabel: String { EditorialMath.formatShortDuration(minutes: lightMinutes) }
    var remLabel: String { EditorialMath.formatShortDuration(minutes: remMinutes) }
    var wakeLabel: String { EditorialMath.formatShortDuration(minutes: wakeMinutes) }

    var summaryRangeLabel: String? {
        guard let onset = onsetTimeLabel, let wake = wakeTimeLabel else { return nil }
        return "\(onset) – \(wake)"
    }
}

/// One horizontal proportional slice inside the sleep bar.
struct StageSlice: Identifiable, Equatable, Sendable {
    enum Stage: String, Sendable {
        case deep, light, rem, wake
    }

    let id: Int
    let stage: Stage
    let fraction: Double           // 0...1 of total bar width
}

/// Entity 2: A single raw signal value for one day with unit-accurate formatting.
struct SignalReading: Equatable, Sendable {
    let key: SignalKey
    let value: Double
    let formattedValue: String
    let deltaText: String?
    let isFavorable: Bool?         // nil = neutral / descriptive only
}

/// Entity 3: Rolling personal baseline (IQR + median + z-score) for one signal.
struct PersonalBaseline: Identifiable, Equatable, Sendable {
    var id: SignalKey { key }
    let key: SignalKey
    let currentValue: Double?
    let formattedCurrent: String
    let zScoreLabel: String
    let median: Double
    let q1: Double
    let q3: Double
    let axisMin: Double
    let axisMax: Double
    let history: [Double]          // oldest -> newest values within window
    let sampleCount: Int
    let isAboveBand: Bool
    let isBelowBand: Bool

    /// Normalized 0...1 positions for rendering `EditorialRangeBandBar`.
    var q1Position: Double { EditorialMath.normalize(q1, min: axisMin, max: axisMax) }
    var q3Position: Double { EditorialMath.normalize(q3, min: axisMin, max: axisMax) }
    var medianPosition: Double { EditorialMath.normalize(median, min: axisMin, max: axisMax) }
    var currentPosition: Double? {
        guard let currentValue else { return nil }
        return EditorialMath.normalize(currentValue, min: axisMin, max: axisMax)
    }

    var normalBandLabel: String {
        switch key {
        case .hrv:
            return "normal \(Int(q1.rounded()))–\(Int(q3.rounded()))"
        case .rhr:
            return "normal \(Int(q1.rounded()))–\(Int(q3.rounded()))"
        case .sleepDuration:
            return "normal \(EditorialMath.formatShortDuration(minutes: q1 * 60))–\(EditorialMath.formatShortDuration(minutes: q3 * 60))"
        case .respRate:
            return String(format: "normal %.1f–%.1f", q1, q3)
        case .skinTemp:
            return String(format: "normal %+.1f–%+.1f°", q1, q3)
        case .strain:
            return String(format: "normal %.1f–%.1f", q1, q3)
        }
    }

    var axisMinLabel: String { EditorialMath.formatAxisTick(axisMin, key: key) }
    var axisMaxLabel: String { EditorialMath.formatAxisTick(axisMax, key: key) }
}

/// A conservative, explainable daily plan derived only from current sleep need, recovery,
/// sleep debt, and recent respiratory/resting-heart-rate drift.
struct EditorialDailyPlan: Equatable, Sendable {
    let status: String
    let headline: String
    let emphasis: String
    let sleepTargetMinutes: Double?
    let strainCeiling: String?
    let bedtimeLabel: String?
    let reason: String
}

/// One honest n-of-1 behavior association for the editorial Today/Insights surfaces.
struct EditorialBehaviorInsight: Equatable, Sendable {
    let behavior: String
    let outcome: String
    let deltaText: String
    let sampleText: String
    let timingText: String
    let confidenceText: String
    let sentence: String
}

/// Entity 4: Unified chronological item for the Log tab.
struct TimelineEvent: Identifiable, Equatable, Sendable {
    enum Kind: String, Sendable {
        case sleep
        case nap
        case baseline
        case workout
        case journal
    }

    let id: String
    let sortTimestamp: Int         // unix seconds for deterministic ordering
    let timeLabel: String          // "23:18" or "09:15"
    let kind: Kind
    let title: String
    let detail: String?
    let chips: [(label: String, value: String)]
    let sleepBar: SleepBreakdown?
    let deletableQuestion: String? // set only for native noop-journal entries

    static func == (lhs: TimelineEvent, rhs: TimelineEvent) -> Bool {
        lhs.id == rhs.id &&
        lhs.sortTimestamp == rhs.sortTimestamp &&
        lhs.timeLabel == rhs.timeLabel &&
        lhs.kind == rhs.kind &&
        lhs.title == rhs.title &&
        lhs.detail == rhs.detail &&
        lhs.chips.count == rhs.chips.count &&
        zip(lhs.chips, rhs.chips).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 } &&
        lhs.sleepBar == rhs.sleepBar &&
        lhs.deletableQuestion == rhs.deletableQuestion
    }
}

// MARK: - Pure statistical & formatting helpers

enum EditorialMath {
    /// Linearly interpolated percentile on an already-sorted or unsorted array.
    static func percentile(_ values: [Double], p: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        if sorted.count == 1 { return sorted[0] }
        let clampedP = max(0, min(1, p))
        let index = clampedP * Double(sorted.count - 1)
        let lo = Int(floor(index))
        let hi = Int(ceil(index))
        if lo == hi { return sorted[lo] }
        let weight = index - Double(lo)
        return sorted[lo] + (sorted[hi] - sorted[lo]) * weight
    }

    static func median(_ values: [Double]) -> Double? {
        percentile(values, p: 0.5)
    }

    static func mean(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    static func standardDeviation(_ values: [Double]) -> Double? {
        guard values.count >= 2, let m = mean(values) else { return nil }
        let variance = values.reduce(0) { $0 + pow($1 - m, 2) } / Double(values.count - 1)
        let sd = sqrt(variance)
        return sd > 1e-6 ? sd : nil
    }

    static func zScore(current: Double, baseline: [Double]) -> Double? {
        guard let m = mean(baseline), let sd = standardDeviation(baseline) else { return nil }
        return (current - m) / sd
    }

    static func normalize(_ value: Double, min lo: Double, max hi: Double) -> Double {
        let span = hi - lo
        guard span > 1e-6 else { return 0.5 }
        return max(0.0, min(1.0, (value - lo) / span))
    }

    /// Builds a PersonalBaseline for one signal from the ordered window history (oldest -> newest).
    static func buildBaseline(
        key: SignalKey,
        current: Double?,
        history: [Double]
    ) -> PersonalBaseline? {
        let pool = history.isEmpty ? (current.map { [$0] } ?? []) : history
        guard !pool.isEmpty,
              let med = median(pool),
              let q1 = percentile(pool, p: 0.25),
              let q3 = percentile(pool, p: 0.75) else { return nil }

        let allValues = current.map { pool + [$0] } ?? pool
        let rawMin = allValues.min() ?? med
        let rawMax = allValues.max() ?? med
        let spread = max(rawMax - rawMin, key == .skinTemp ? 0.8 : (key == .respRate ? 1.5 : 4.0))
        let pad = spread * 0.22
        let axisMin = rawMin - pad
        let axisMax = rawMax + pad

        let zLabel: String
        if let current, let z = zScore(current: current, baseline: pool) {
            zLabel = String(format: "%+.1fσ", z)
        } else if pool.count < 4 {
            zLabel = "calibrating"
        } else {
            zLabel = "—"
        }

        let isAbove = current.map { $0 > q3 } ?? false
        let isBelow = current.map { $0 < q1 } ?? false

        return PersonalBaseline(
            key: key,
            currentValue: current,
            formattedCurrent: current.map { formatSignal($0, key: key) } ?? "—",
            zScoreLabel: zLabel,
            median: med,
            q1: q1,
            q3: q3,
            axisMin: axisMin,
            axisMax: axisMax,
            history: pool,
            sampleCount: pool.count,
            isAboveBand: isAbove,
            isBelowBand: isBelow
        )
    }

    /// Produces a calm, single-sentence verdict without exclamation marks or gamified hype.
    static func verdict(
        recoveryPct: Int?,
        hrvDelta: Double?,
        sleepMinutes: Double?
    ) -> (lead: String, emphasis: String, brief: String) {
        guard let rec = recoveryPct else {
            return (
                "Sync to",
                "baseline.",
                "Wear your WHOOP 4.0 overnight and sync to populate your morning brief."
            )
        }

        let sleepText = sleepMinutes.map { formatDuration(minutes: $0) }
        if rec >= 70 {
            let detail: String
            if let d = hrvDelta, d >= 2, let s = sleepText {
                detail = "HRV sits \(Int(d.rounded())) ms above your recent average after \(s) of sleep. Good window for a demanding session."
            } else if let s = sleepText {
                detail = "Recovered cleanly after \(s) of sleep. Room for steady or demanding work today."
            } else {
                detail = "Autonomic markers sit comfortably in your upper range today."
            }
            return ("Ready to", "push.", detail)
        } else if rec >= 45 {
            let detail: String
            if let s = sleepText {
                detail = "After \(s) of sleep, signals sit near your normal band. Moderate aerobic or technical work fits cleanly."
            } else {
                detail = "Signals sit close to your rolling baseline. Steady effort fits best today."
            }
            return ("Keep it", "steady.", detail)
        } else {
            let detail: String
            if let d = hrvDelta, d <= -3 {
                detail = "Overnight HRV dipped \(Int(abs(d).rounded())) ms below your recent average. Favor walking, mobility, and an early night."
            } else {
                detail = "Recovery sits in your lower band. Keep output light and protect tonight's sleep window."
            }
            return ("Take it", "easy.", detail)
        }
    }

    static func formatSignal(_ value: Double, key: SignalKey) -> String {
        switch key {
        case .hrv: return "\(Int(value.rounded())) ms"
        case .rhr: return "\(Int(value.rounded())) bpm"
        case .sleepDuration: return formatDuration(minutes: value * 60)
        case .respRate: return String(format: "%.1f /m", value)
        case .skinTemp: return String(format: "%+.1f°C", value)
        case .strain: return String(format: "%.1f", value)
        }
    }

    static func formatAxisTick(_ value: Double, key: SignalKey) -> String {
        switch key {
        case .hrv, .rhr: return "\(Int(value.rounded()))"
        case .sleepDuration: return formatShortDuration(minutes: value * 60)
        case .respRate, .strain: return String(format: "%.1f", value)
        case .skinTemp: return String(format: "%+.1f°", value)
        }
    }

    static func formatDuration(minutes: Double) -> String {
        let total = max(0, Int(minutes.rounded()))
        let h = total / 60
        let m = total % 60
        return h > 0 ? "\(h)h \(String(format: "%02d", m))m" : "\(m)m"
    }

    static func formatShortDuration(minutes: Double) -> String {
        let total = max(0, Int(minutes.rounded()))
        let h = total / 60
        let m = total % 60
        return "\(h):\(String(format: "%02d", m))"
    }

    static func formatSignedDelta(_ delta: Double, unit: String, decimals: Int = 0) -> String {
        let formatted: String
        if decimals == 0 {
            let rounded = Int(delta.rounded())
            if rounded == 0 { return "Baseline" }
            formatted = rounded > 0 ? "+\(rounded)" : "−\(abs(rounded))"
        } else {
            if abs(delta) < 0.05 { return "Baseline" }
            let sign = delta > 0 ? "+" : "−"
            formatted = "\(sign)\(String(format: "%.\(decimals)f", abs(delta)))"
        }
        return unit.isEmpty ? "\(formatted) vs avg" : "\(formatted) \(unit)"
    }
}
