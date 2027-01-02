import Foundation
import StrandAnalytics

// MARK: - Four-entity Editorial × Swiss view-model schema
//
// Decouples presentation from NOOP's storage structs so upstream changes to
// WhoopStore / StrandAnalytics only ever touch EditorialDataStore.swift.

/// The five top-level tabs of the Editorial iPhone app (Today · Activity · Sleep · Body · More).
enum EditorialTab: String, CaseIterable, Identifiable, Sendable {
    case today
    case activity
    case sleep
    case body
    case more

    var id: String { rawValue }

    var label: String {
        switch self {
        case .today: return "Today"
        case .activity: return "Activity"
        case .sleep: return "Sleep"
        case .body: return "Body"
        case .more: return "More"
        }
    }
}

/// Routes pushed inside the More tab's navigation stack.
enum EditorialMoreRoute: String, Hashable, Identifiable, Sendable {
    case log
    case archive

    var id: String { rawValue }
}

/// A detected HR window held for review. The persisted include flag lets an excluded detection remain
/// available for a later review, matching the reversible sleep interval flow.
struct EditorialDetectedWorkoutReview: Identifiable, Codable, Equatable, Sendable {
    let startSec: Int
    let endSec: Int
    let avgBpm: Int
    let peakBpm: Int
    let durationMin: Int
    var isIncluded: Bool

    var id: String { "\(startSec):\(endSec)" }

    var candidate: DetectedWorkout {
        DetectedWorkout(startSec: startSec, endSec: endSec, avgBpm: avgBpm,
                        peakBpm: peakBpm, durationMin: durationMin)
    }

    init(candidate: DetectedWorkout, isIncluded: Bool = true) {
        startSec = candidate.startSec
        endSec = candidate.endSec
        avgBpm = candidate.avgBpm
        peakBpm = candidate.peakBpm
        durationMin = candidate.durationMin
        self.isIncluded = isIncluded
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

    /// Direction that is generally favorable, when the signal has a simple direction.
    var higherIsBetter: Bool? {
        switch self {
        case .hrv: return true
        case .rhr: return false
        case .sleepDuration, .respRate:
            return nil
        case .skinTemp, .strain: return nil
        }
    }

    var bodyMeaning: String {
        switch self {
        case .hrv: return "Variation in timing between heartbeats."
        case .rhr: return "Heartbeats per minute during a low-activity sleep period."
        case .sleepDuration: return "Time asleep across the night."
        case .respRate: return "Breaths per minute while asleep."
        case .skinTemp: return "Wrist skin-temperature change from your baseline."
        case .strain: return "Cardiovascular load accumulated through the day."
        }
    }

    var bodyDirection: String {
        switch self {
        case .hrv: return "Higher often favorable · personal trend matters most"
        case .rhr: return "Lower often favorable · compare with your usual"
        case .sleepDuration: return "Closer to your personal need · not simply more"
        case .respRate: return "No universal better direction · steadiness is useful"
        case .skinTemp: return "No universal better direction · not core temperature"
        case .strain: return "No universal better direction · use activity context"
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

/// Estimated VO₂ max shown as a slower-moving fitness metric on the Body tab.
struct EditorialVo2MaxSummary: Equatable, Sendable {
    let currentValue: Double
    let formattedValue: String
    let deltaText: String?
    let history: [Double]
    let methodLabel: String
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
    /// Canonical journal question behind the behavior, used by `LOG TONIGHT →` to focus the check-in.
    let question: String?
}

/// One out-of-band signal row in Today's "What moved" ledger.
struct TodayMovedSignal: Identifiable, Equatable, Sendable {
    var id: SignalKey { key }
    let key: SignalKey
    let label: String
    let tone: EditorialSignalTone
    let isAbove: Bool
    let valueText: String
    let statusText: String
}

/// Compact reading of Today's four body signals against their 14-day personal bands.
struct TodayMovedSummary: Equatable, Sendable {
    let rows: [TodayMovedSignal]          // out-of-band rows, max 3, unfavorable first
    let inRangeText: String?              // "Resp rate · Skin temp in range"
    let calibratingText: String?          // "HRV still calibrating"

    var hasContent: Bool { !rows.isEmpty || inRangeText != nil || calibratingText != nil }
}

/// One inline run of the hero "Why N" sentence: a tone-tagged driver or plain joining text.
struct EditorialWhySegment: Equatable, Sendable {
    let text: String
    let tone: EditorialSignalTone?
}

/// Hero driver sentence explaining the recovery score: toned drivers plus the sleep counterweight.
struct EditorialRecoveryWhy: Equatable, Sendable {
    let score: Int
    let segments: [EditorialWhySegment]

    var kicker: String { "Why \(score)" }

    /// Plain-text rendering (toned runs prefixed with a square marker) for tests and VoiceOver.
    var plainText: String {
        segments.map { ($0.tone == nil ? "" : "■ ") + $0.text }.joined()
    }
}

/// Today's accumulated strain measured against the daily plan's ceiling.
struct EditorialStrainProgress: Equatable, Sendable {
    let value: Double
    let valueText: String
    let ceilingText: String
    let fraction: Double        // 0...1 of the ceiling
    let isNearCeiling: Bool     // ≥ 90% of the ceiling — the bar switches to amber
}

/// How a night's sleep figures were produced, when it is worth naming on Today.
enum EditorialSleepProvenance: String, Equatable, Sendable {
    case hrOnly
    case imported

    var chipText: String {
        switch self {
        case .hrOnly: return "HR-ONLY"
        case .imported: return "IMPORTED"
        }
    }

    var detailText: String {
        switch self {
        case .hrOnly:
            return "Stages estimated from heart rate alone — motion staging wasn't available."
        case .imported:
            return "Imported sleep — not staged from your strap's motion and heart-rate data."
        }
    }
}

/// The "Building pattern" card's calibrating state when no behavior has evidence yet.
struct EditorialPatternCalibration: Equatable, Sendable {
    static let targetCheckIns = 5

    let closestLabel: String?      // display label of the closest behavior, e.g. "Late meal"
    let completed: Int             // 0...target paired check-ins toward the first pattern
    let target: Int
    let hasHistory: Bool           // any journal answer logged at all

    var remaining: Int { max(0, target - completed) }
    var title: String { "No patterns yet" }

    var sentence: String {
        guard hasHistory, remaining > 0 else {
            return "Keep checking in — patterns build after a few mornings."
        }
        let noun = remaining == 1 ? "check-in" : "check-ins"
        return "Answer \(remaining) more morning \(noun) to unlock your first pattern — like late meals and your next-morning sleep."
    }

    var legendLeft: String? { closestLabel.map { "Closest pattern: \($0)" } }
    var legendRight: String { "\(completed) of \(target) check-ins" }
}

/// One of the four morning check-in habits surfaced on Today.
struct EditorialCheckInQuestion: Identifiable, Equatable, Sendable {
    var id: String { question }
    let question: String    // canonical journal key (exact-match label for BehaviorInsights)
    let label: String       // short display label, e.g. "Late meal"
}

/// The four-question morning check-in catalog shared by Today and its check-in sheet.
enum EditorialCheckInCatalog {
    static let questions: [EditorialCheckInQuestion] = [
        EditorialCheckInQuestion(question: "Did you have caffeine late in the day?", label: "Caffeine late"),
        EditorialCheckInQuestion(question: "Did you drink any alcohol?", label: "Alcohol"),
        EditorialCheckInQuestion(question: "Did you eat close to bedtime?", label: "Late meal"),
        EditorialCheckInQuestion(question: "Did you feel stressed?", label: "Stress")
    ]

    /// Short display label for a canonical check-in question, or nil for other journal items.
    static func label(for question: String) -> String? {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = questions.first(where: { $0.question == trimmed }) { return exact.label }
        let lowered = trimmed.lowercased()
        return questions.first(where: { $0.question.lowercased() == lowered })?.label
    }
}

/// Today's morning check-in answers, keyed by canonical journal question.
struct EditorialCheckInDigest: Equatable, Sendable {
    let dayKey: String
    let questions: [EditorialCheckInQuestion]
    let answers: [String: Bool]       // question -> yes/no; missing = unanswered

    var answeredCount: Int {
        questions.reduce(0) { $0 + (answers[$1.question] == nil ? 0 : 1) }
    }
    var isAnswered: Bool { answeredCount > 0 }
    var remainingCount: Int { max(0, questions.count - answeredCount) }

    var statusText: String { isAnswered ? "Logged" : "\(questions.count) questions" }

    var noteText: String {
        if isAnswered {
            let habits = answeredCount == 1 ? "1 habit" : "\(answeredCount) habits"
            return "\(habits) logged for last night. Patterns build as mornings add up."
        }
        return "Log last night's habits — it's what builds your patterns."
    }

    var buttonTitle: String { isAnswered ? "Edit today's check-in" : "Answer today's check-in" }
    var buttonMeta: String { isAnswered ? "EDIT →" : "20 SEC · START →" }
}

/// The single activity line in Today's footer.
struct EditorialTodayActivity: Equatable, Sendable {
    let text: String
    let noteCount: Int       // journal notes counted at right; 0 hides the count
    let isMuted: Bool        // true for the "Nothing logged yet today" fallback
}

struct EditorialStepCount: Equatable, Sendable {
    let count: Int
    let isEstimated: Bool
}

/// Presentation-only bundle of the derived Today v3 values, computed from one store snapshot.
struct EditorialTodayDigest: Equatable, Sendable {
    let dayKey: String
    let isToday: Bool
    let recoverySeries: [Double]                  // last 7 days recovery %, oldest -> newest
    let moved: TodayMovedSummary
    let why: EditorialRecoveryWhy?
    let sleepComparison: String?
    let napText: String?
    let sleepProvenance: EditorialSleepProvenance?
    let strain: EditorialStrainProgress?
    let checkIn: EditorialCheckInDigest?          // non-nil only on today
    let calibration: EditorialPatternCalibration? // non-nil only when no behavior insight
    let steps: EditorialStepCount?
    let activity: EditorialTodayActivity

    var activityKicker: String { isToday ? "Today so far" : "That day" }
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

// MARK: - Today v3 narrative builders

/// Pure builders for the Today v3 surfaces: "What moved", "Why N", sleep comparison, plan
/// recommendation, strain progress, calibrating pattern, and the today-so-far activity line.
enum EditorialTodayNarrative {
    static let movedKeys: [SignalKey] = [.hrv, .rhr, .respRate, .skinTemp]
    static let calibratingSampleThreshold = 4
    static let maxMovedRows = 3

    // MARK: What moved

    /// Display label for a moved/in-range row (sentence case, unlike `SignalKey.shortLabel`).
    static func movedLabel(for key: SignalKey) -> String {
        switch key {
        case .hrv: return "HRV"
        case .rhr: return "Resting HR"
        case .respRate: return "Resp rate"
        case .skinTemp: return "Skin temp"
        case .sleepDuration: return "Sleep"
        case .strain: return "Strain"
        }
    }

    /// Lowercase driver phrasing used inside the "Why N" sentence.
    static func driverName(for key: SignalKey) -> String {
        switch key {
        case .hrv: return "HRV"
        case .rhr: return "resting HR"
        case .respRate: return "resp rate"
        case .skinTemp: return "skin temp"
        case .sleepDuration: return "sleep"
        case .strain: return "strain"
        }
    }

    /// Unit suffix appended after the baseline's "normal x–y" band label.
    static func movedStatusUnit(for key: SignalKey) -> String {
        switch key {
        case .hrv: return " ms"
        case .rhr: return " bpm"
        case .respRate: return " /m"
        case .skinTemp: return ""
        case .sleepDuration, .strain: return ""
        }
    }

    /// Tone for an out-of-band signal: unfavorable directions are hot/amber, favorable are sage.
    static func movedTone(key: SignalKey, isAbove: Bool) -> EditorialSignalTone {
        switch key {
        case .hrv: return isAbove ? .good : .low
        case .rhr: return isAbove ? .warn : .good
        case .respRate: return isAbove ? .warn : .neutral
        case .skinTemp: return isAbove ? .warn : .neutral
        case .sleepDuration, .strain: return .neutral
        }
    }

    private static func toneRank(_ tone: EditorialSignalTone) -> Int {
        switch tone {
        case .low: return 0
        case .warn: return 1
        case .good: return 2
        case .neutral: return 3
        }
    }

    /// Builds "What moved" from the 14-day baselines: out-of-band rows (max 3, unfavorable
    /// first), one collapsed in-range line, and a separate calibrating line. Signals with fewer
    /// than 4 samples are never called "in range".
    static func movedSummary(from baselines: [PersonalBaseline]) -> TodayMovedSummary {
        var byKey: [SignalKey: PersonalBaseline] = [:]
        for baseline in baselines where byKey[baseline.key] == nil {
            byKey[baseline.key] = baseline
        }

        var rows: [TodayMovedSignal] = []
        var inRange: [String] = []
        var calibrating: [String] = []

        for key in movedKeys {
            guard let baseline = byKey[key], let current = baseline.currentValue else { continue }
            let label = movedLabel(for: key)
            if baseline.sampleCount < calibratingSampleThreshold {
                calibrating.append(label)
                continue
            }
            if baseline.isAboveBand || baseline.isBelowBand {
                let isAbove = baseline.isAboveBand
                let direction = isAbove ? "above" : "below"
                let unit = movedStatusUnit(for: key)
                rows.append(TodayMovedSignal(
                    key: key,
                    label: label,
                    tone: movedTone(key: key, isAbove: isAbove),
                    isAbove: isAbove,
                    valueText: EditorialMath.formatSignal(current, key: key),
                    statusText: "\(direction) your \(baseline.normalBandLabel)\(unit) range"
                ))
            } else {
                inRange.append(label)
            }
        }

        rows.sort { a, b in
            let rankA = toneRank(a.tone)
            let rankB = toneRank(b.tone)
            if rankA != rankB { return rankA < rankB }
            let indexA = movedKeys.firstIndex(of: a.key) ?? 0
            let indexB = movedKeys.firstIndex(of: b.key) ?? 0
            return indexA < indexB
        }

        let capped = Array(rows.prefix(maxMovedRows))
        let inRangeText = inRange.isEmpty ? nil : inRange.joined(separator: " · ") + " in range"
        let calibratingText = calibrating.isEmpty ? nil : calibrating.joined(separator: " · ") + " still calibrating"
        return TodayMovedSummary(rows: capped, inRangeText: inRangeText, calibratingText: calibratingText)
    }

    // MARK: Why N

    /// Sleep-need ratio tone: ≥ 90% good, ≥ 75% warn, otherwise low.
    static func sleepNeedTone(percent: Double) -> EditorialSignalTone {
        if percent >= 90 { return .good }
        if percent >= 75 { return .warn }
        return .low
    }

    /// "8h" / "7.5h" sleep-need label (mirrors `EditorialSleepFormat.needShort`).
    static func needShortLabel(minutes: Double) -> String {
        let hours = minutes / 60.0
        if abs(hours.rounded() - hours) < 0.05 { return "\(Int(hours.rounded()))h" }
        return String(format: "%.1fh", hours)
    }

    private static func capitalizeFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased() + text.dropFirst()
    }

    private static func clauses(
        _ items: [(text: String, tone: EditorialSignalTone)],
        capitalizeFirst: Bool
    ) -> [EditorialWhySegment] {
        var out: [EditorialWhySegment] = []
        for (index, item) in items.enumerated() {
            var text = item.text
            if index == 0 && capitalizeFirst { text = EditorialTodayNarrative.capitalizeFirst(text) }
            out.append(EditorialWhySegment(text: text, tone: item.tone))
            if index < items.count - 1 {
                let joiner = index == items.count - 2 ? " and " : ", "
                out.append(EditorialWhySegment(text: joiner, tone: nil))
            }
        }
        return out
    }

    /// Builds the hero "Why N" sentence from the out-of-band rows (neutral rows excluded) plus
    /// the sleep-need ratio. Returns nil when there is no score or nothing to attribute.
    static func recoveryWhy(
        score: Int?,
        moved: TodayMovedSummary,
        sleepMinutes: Double?,
        sleepNeedMinutes: Double?
    ) -> EditorialRecoveryWhy? {
        guard let score else { return nil }

        var negatives: [(text: String, tone: EditorialSignalTone)] = []
        var positives: [(text: String, tone: EditorialSignalTone)] = []

        for row in moved.rows {
            let direction = row.isAbove ? "above" : "below"
            let phrase = "\(driverName(for: row.key)) \(direction) normal"
            switch row.tone {
            case .low, .warn: negatives.append((phrase, row.tone))
            case .good: positives.append((phrase, row.tone))
            case .neutral: break
            }
        }

        if let sleepMinutes, let sleepNeedMinutes, sleepMinutes > 0, sleepNeedMinutes > 0 {
            let percent = sleepMinutes / sleepNeedMinutes * 100.0
            let tone = sleepNeedTone(percent: percent)
            let rounded = Int(percent.rounded())
            let phrase = "sleep covered \(rounded)% of your \(needShortLabel(minutes: sleepNeedMinutes)) need"
            if tone == .good {
                positives.append((phrase, tone))
            } else {
                negatives.append((phrase, tone))
            }
        }

        var segments: [EditorialWhySegment] = []
        if !negatives.isEmpty {
            segments.append(contentsOf: clauses(negatives, capitalizeFirst: true))
            if positives.isEmpty {
                segments.append(EditorialWhySegment(text: " held the score down.", tone: nil))
            } else {
                segments.append(EditorialWhySegment(text: " held the score down; ", tone: nil))
                segments.append(contentsOf: clauses(positives, capitalizeFirst: false))
                segments.append(EditorialWhySegment(text: ".", tone: nil))
            }
        } else if !positives.isEmpty {
            let lead = moved.rows.isEmpty
                ? "No signals outside your normal band; "
                : "No signals dragged the score down; "
            segments.append(EditorialWhySegment(text: lead, tone: nil))
            segments.append(contentsOf: clauses(positives, capitalizeFirst: false))
            segments.append(EditorialWhySegment(text: ".", tone: nil))
        } else if !moved.rows.isEmpty {
            segments.append(EditorialWhySegment(text: "No signals dragged the score down.", tone: nil))
        } else {
            return nil
        }
        return EditorialRecoveryWhy(score: score, segments: segments)
    }

    // MARK: Sleep

    /// "35m more than your 14-day median · 96% of your 8h need". Each clause drops independently.
    static func sleepComparison(
        asleepMinutes: Double?,
        medianMinutes: Double?,
        needMinutes: Double?
    ) -> String? {
        guard let asleepMinutes, asleepMinutes > 0 else { return nil }
        var clauses: [String] = []
        if let medianMinutes, medianMinutes > 0 {
            let delta = Int((asleepMinutes - medianMinutes).rounded())
            if delta == 0 {
                clauses.append("Right at your 14-day median")
            } else if delta > 0 {
                clauses.append("\(delta)m more than your 14-day median")
            } else {
                clauses.append("\(abs(delta))m less than your 14-day median")
            }
        }
        if let needMinutes, needMinutes > 0 {
            let percent = Int((asleepMinutes / needMinutes * 100.0).rounded())
            clauses.append("\(percent)% of your \(needShortLabel(minutes: needMinutes)) need")
        }
        return clauses.isEmpty ? nil : clauses.joined(separator: " · ")
    }

    /// "+ 25m nap" chip text, or nil when the day has no nap asleep time.
    static func napText(minutes: Double?) -> String? {
        guard let minutes, minutes >= 1 else { return nil }
        return "+ \(EditorialMath.formatDuration(minutes: minutes)) nap"
    }

    // MARK: Plan

    /// One-sentence recommendation from the plan's ceiling, bedtime, and sleep target.
    static func planRecommendation(
        strainCeiling: String?,
        bedtimeLabel: String?,
        sleepTargetMinutes: Double?
    ) -> String? {
        let ceiling = (strainCeiling ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let bedtime = (bedtimeLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let target = sleepTargetMinutes ?? 0

        let sleepClause: String?
        switch (!bedtime.isEmpty, target > 0) {
        case (true, true):
            sleepClause = "in bed by \(bedtime) for \(EditorialMath.formatDuration(minutes: target))"
        case (true, false):
            sleepClause = "in bed by \(bedtime)"
        case (false, true):
            sleepClause = "aim for \(EditorialMath.formatDuration(minutes: target)) of sleep"
        case (false, false):
            sleepClause = nil
        }

        if !ceiling.isEmpty, let sleepClause {
            return "Keep strain under \(ceiling) and \(sleepClause)."
        }
        if !ceiling.isEmpty {
            return "Keep strain under \(ceiling)."
        }
        if let sleepClause {
            return capitalizeFirst(sleepClause) + "."
        }
        return nil
    }

    /// Live strain-vs-ceiling progress; nil until both today's strain and a numeric ceiling exist.
    static func strainProgress(strain: Double?, ceilingText: String?) -> EditorialStrainProgress? {
        guard let strain, strain >= 0,
              let ceilingText,
              let ceiling = Double(ceilingText.trimmingCharacters(in: .whitespacesAndNewlines)),
              ceiling > 0 else { return nil }
        let fraction = max(0.0, min(1.0, strain / ceiling))
        return EditorialStrainProgress(
            value: strain,
            valueText: String(format: "%.1f", strain),
            ceilingText: ceilingText,
            fraction: fraction,
            isNearCeiling: strain / ceiling >= 0.9
        )
    }

    // MARK: Pattern calibration

    /// Calibrating state for the Building pattern card (shown when no behavior has evidence yet).
    static func patternCalibration(
        closestQuestion: String?,
        completed: Int,
        hasHistory: Bool
    ) -> EditorialPatternCalibration {
        let target = EditorialPatternCalibration.targetCheckIns
        let clamped = max(0, min(target, completed))
        let label = closestQuestion.map { EditorialCheckInCatalog.label(for: $0) ?? $0 }
        return EditorialPatternCalibration(
            closestLabel: label,
            completed: clamped,
            target: target,
            hasHistory: hasHistory
        )
    }

    // MARK: Today so far

    /// "Workout · Lunch run · 42m · strain 9.1".
    static func workoutActivity(name: String?, durationMinutes: Double?, strain: Double?) -> String {
        var parts: [String] = ["Workout"]
        if let name, !name.isEmpty { parts.append(name) }
        if let durationMinutes, durationMinutes >= 1 {
            parts.append(EditorialMath.formatDuration(minutes: durationMinutes))
        }
        if let strain {
            parts.append(String(format: "strain %.1f", strain))
        }
        return parts.joined(separator: " · ")
    }

    /// Journal-only fallback: the note count moves into the line so it is not shown twice.
    static func notesOnlyActivity(count: Int) -> EditorialTodayActivity {
        let text = count == 1 ? "1 note logged" : "\(count) notes logged"
        return EditorialTodayActivity(text: text, noteCount: 0, isMuted: false)
    }

    /// Empty fallback for a day with no workout or notes.
    static func nothingActivity(isToday: Bool) -> EditorialTodayActivity {
        EditorialTodayActivity(
            text: isToday ? "Nothing logged yet today" : "Nothing logged that day",
            noteCount: 0,
            isMuted: true
        )
    }

    // MARK: Day arithmetic

    /// Shifts a "yyyy-MM-dd" day key by `delta` days using a fixed UTC calendar (mirrors
    /// `CorrelationEngine.shiftDay`). Returns nil when the input cannot be parsed.
    static func shiftDayKey(_ day: String, by delta: Int) -> String? {
        if delta == 0 { return day }
        let parts = day.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let year = Int(parts[0]), let month = Int(parts[1]), let dayOfMonth = Int(parts[2]),
              (1...12).contains(month), dayOfMonth >= 1 else { return nil }
        var comps = DateComponents()
        comps.year = year; comps.month = month; comps.day = dayOfMonth
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard let base = calendar.date(from: comps),
              let shifted = calendar.date(byAdding: .day, value: delta, to: base) else { return nil }
        comps = calendar.dateComponents([.year, .month, .day], from: shifted)
        guard let y = comps.year, let m = comps.month, let d = comps.day else { return nil }
        return String(format: "%04d-%02d-%02d", y, m, d)
    }
}
