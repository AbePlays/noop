#if os(iOS)
import Foundation
import StrandDesign
import StrandAnalytics
import WhoopStore

// MARK: - Editorial Sleep view models
//
// The Sleep tab's single-night page is built entirely from upstream SleepModel / Night / Stages
// plus the existing DailyMetric caches. Nothing here adds a new sleep algorithm: the builder
// below calls SleepModel.build for the newest night and the same pure SleepModel static helpers
// (navDays, mergeDay, debtLedger, durationTrendPoints, consistencySeries) for older nights.

enum EditorialSleepTone: Equatable, Sendable {
    case good
    case warn
    case bad
    case neutral
}

/// Per-stage minutes for one night or for the 14-day typical baseline.
struct EditorialStageTotals: Equatable, Sendable {
    let deep: Double
    let rem: Double
    let light: Double
    let awake: Double

    static let zero = EditorialStageTotals(deep: 0, rem: 0, light: 0, awake: 0)

    var asleep: Double { deep + rem + light }
    var total: Double { asleep + awake }

    func minutes(for stage: SleepStage) -> Double {
        switch stage {
        case .deep: return deep
        case .rem: return rem
        case .light: return light
        case .awake: return awake
        }
    }
}

/// One hypnogram segment, in seconds from the night's onset.
struct EditorialSleepSegment: Identifiable, Equatable, Sendable {
    let id: Int
    let stage: SleepStage
    let start: Double
    let end: Double

    var duration: Double { max(0, end - start) }
}

struct EditorialSleepVital: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let valueText: String
    let unit: String
    let deltaText: String
    let tone: EditorialSleepTone
    let spark: [Double]
}

struct EditorialSleepDebtBar: Identifiable, Equatable, Sendable {
    let id: String
    let dayKey: String
    let deltaMin: Double
    let isCurrent: Bool
}

struct EditorialSleepDebtSummary: Equatable, Sendable {
    let headline: String
    let isInDebt: Bool
    let needMin: Double
    let averageLabel: String
    let underNeedText: String
    let bars: [EditorialSleepDebtBar]
    let nightCount: Int
}

struct EditorialSleepTrend: Equatable, Sendable {
    let values: [Double]          // hours, oldest -> newest (selected night is the last point)
    let averageLabel: String?
    let needHours: Double
}

struct EditorialSleepVerdict: Equatable, Sendable {
    let lead: String
    let emphasis: String
    let tail: String
    let tone: EditorialSleepTone

    static func make(
        hasStages: Bool,
        hasTimeline: Bool,
        asleepMin: Double,
        needMin: Double,
        deepMin: Double,
        remMin: Double,
        typicalDeepMin: Double?,
        typicalRemMin: Double?,
        performancePct: Int?,
        hrvDelta: Double?
    ) -> EditorialSleepVerdict {
        if !hasStages {
            return EditorialSleepVerdict(
                lead: "No stage data — ",
                emphasis: "this night couldn't be staged",
                tail: ".",
                tone: .neutral
            )
        }
        if !hasTimeline {
            return EditorialSleepVerdict(
                lead: "Imported night — ",
                emphasis: "stage totals",
                tail: " are in, the timeline isn't.",
                tone: .neutral
            )
        }

        let ratio = needMin > 0 ? asleepMin / needMin : 0
        let perf = performancePct ?? Int((ratio * 100).rounded())
        let deepAbove = typicalDeepMin.map { deepMin >= $0 + 5 } ?? false
        let remAbove = typicalRemMin.map { remMin >= $0 + 5 } ?? false

        if ratio >= 0.92 && perf >= 85 {
            if deepAbove && remAbove {
                return EditorialSleepVerdict(lead: "A full night — ", emphasis: "deep and REM",
                                             tail: " sit above your typical band.", tone: .good)
            }
            if deepAbove {
                return EditorialSleepVerdict(lead: "A full night — ", emphasis: "deep",
                                             tail: " sits above your typical band.", tone: .good)
            }
            if remAbove {
                return EditorialSleepVerdict(lead: "A full night — ", emphasis: "REM",
                                             tail: " sits above your typical band.", tone: .good)
            }
            return EditorialSleepVerdict(lead: "A full night — ", emphasis: "the hours",
                                         tail: " are in, stage mix near typical.", tone: .good)
        }

        if ratio < 0.85 || perf < 75 {
            if let hrvDelta, hrvDelta <= -2 {
                return EditorialSleepVerdict(lead: "Short night — ", emphasis: "HRV dipped",
                                             tail: " below your normal band.", tone: .warn)
            }
            return EditorialSleepVerdict(lead: "Short night — ", emphasis: "the deficit",
                                         tail: " shows in your stage ledger.", tone: .warn)
        }

        if let hrvDelta, hrvDelta >= 3 {
            return EditorialSleepVerdict(lead: "Steady night — ", emphasis: "HRV",
                                         tail: " sits above your normal band.", tone: .neutral)
        }
        return EditorialSleepVerdict(lead: "Steady night — ", emphasis: "stage mix",
                                     tail: " sits close to your typical band.", tone: .neutral)
    }
}

struct EditorialSleepNight: Identifiable, Equatable, Sendable {
    var id: String { dayKey }
    let dayKey: String
    let upperDateLabel: String
    let onsetTs: Int
    let wakeTs: Int
    let onsetLabel: String
    let wakeLabel: String
    let asleepMin: Double
    let naps: [EditorialSleepNap]
    let inBedMin: Double
    let needMin: Double
    let efficiencyPct: Int?
    let performancePct: Int?
    let hasStages: Bool
    let hasTimeline: Bool
    let stageTotals: EditorialStageTotals
    let typicalTotals: EditorialStageTotals?
    let segments: [EditorialSleepSegment]
    let timelineDuration: Double
    let verdict: EditorialSleepVerdict
    let vitals: [EditorialSleepVital]
    let debt: EditorialSleepDebtSummary
    let trend: EditorialSleepTrend
    var mainCorrections: [EditorialSleepCorrection] = []

    var napMin: Double? {
        let includedNaps = naps.filter(\.isIncluded)
        guard includedNaps.allSatisfy({ $0.asleepMin != nil }) else { return nil }
        return includedNaps.compactMap(\.asleepMin).reduce(0, +)
    }
}

struct EditorialSleepNap: Identifiable, Equatable, Sendable {
    let id: String
    let startTs: Int
    let windowLabel: String
    let asleepMin: Double?
    var correction: EditorialSleepCorrection? = nil
    var isIncluded: Bool = true
}

struct EditorialSleepCorrection: Identifiable, Equatable, Sendable {
    var id: Int { detectedStartTs }
    let detectedStartTs: Int
    let startTs: Int
    let endTs: Int
    let label: String
    let asleepMin: Double?
    let isIncluded: Bool
}

// MARK: - Formatting helpers

enum EditorialSleepFormat {
    static let dayParser: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let upperDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE d MMM"
        return f
    }()

    static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale.current
        f.dateFormat = "h:mm a"
        return f
    }()

    static func clockLabel(for timestamp: Int) -> String {
        timeFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(timestamp)))
    }

    static func clockRange(from startTimestamp: Int, to endTimestamp: Int) -> String {
        "\(clockLabel(for: startTimestamp))–\(clockLabel(for: endTimestamp))"
    }

    static func upperDateLabel(for dayKey: String) -> String {
        guard let date = dayParser.date(from: dayKey) else { return dayKey.uppercased() }
        return upperDateFormatter.string(from: date).uppercased()
    }

    /// "7h 42m" / "0h 36m" — always hours + padded minutes, matching the sleep ledger.
    static func hoursMinutes(_ minutes: Double) -> String {
        let total = max(0, Int(minutes.rounded()))
        return "\(total / 60)h \(String(format: "%02d", total % 60))m"
    }

    static func needLabel(_ minutes: Double) -> String { hoursMinutes(minutes) }

    /// "8H" or "7.5H" for uppercase micro captions.
    static func needUpper(_ minutes: Double) -> String {
        let h = minutes / 60.0
        if abs(h.rounded() - h) < 0.05 { return "\(Int(h.rounded()))H" }
        return String(format: "%.1fH", h)
    }

    /// "8h" or "7.5h" for "Of 8h need".
    static func needShort(_ minutes: Double) -> String {
        let h = minutes / 60.0
        if abs(h.rounded() - h) < 0.05 { return "\(Int(h.rounded()))h" }
        return String(format: "%.1fh", h)
    }

    /// Signed stage delta: "±0m", "+14m", "−1h 05m".
    static func deltaMinutes(_ minutes: Double) -> String {
        let m = Int(minutes.rounded())
        if m == 0 { return "±0m" }
        let absM = abs(m)
        let h = absM / 60
        let r = absM % 60
        let body = h > 0 ? "\(h)h \(String(format: "%02d", r))m" : "\(r)m"
        return (m > 0 ? "+" : "−") + body
    }

    /// "+13 vs typical" / "−2 vs typical" using a true minus sign.
    static func signedDeltaText(_ delta: Double, decimals: Int) -> String {
        let sign = delta > 0 ? "+" : "−"
        let body = decimals == 0
            ? "\(Int(abs(delta).rounded()))"
            : String(format: "%.\(decimals)f", abs(delta))
        return "\(sign)\(body) vs typical"
    }

    static func fixed(_ value: Double, decimals: Int) -> String {
        decimals == 0 ? "\(Int(value.rounded()))" : String(format: "%.\(decimals)f", value)
    }

    /// Headline split for the large serif masthead: hours part and minute part.
    static func asleepParts(_ minutes: Double) -> (big: String, unit: String) {
        let total = max(0, Int(minutes.rounded()))
        let h = total / 60
        let m = total % 60
        if h > 0 {
            return ("\(h)h", String(format: "%02dm", m))
        }
        return ("\(m)", "m")
    }
}

// MARK: - Night vitals derivation

enum EditorialSleepVitals {
    enum Kind {
        case restingHr
        case hrv
        case respiratory
        case consistency
    }

    static func make(
        id: String,
        name: String,
        value: Double?,
        series: [Double],
        unit: String,
        kind: Kind,
        missingNote: String
    ) -> EditorialSleepVital {
        guard let value, value.isFinite else {
            return EditorialSleepVital(
                id: id, name: name, valueText: "—", unit: "",
                deltaText: missingNote, tone: .neutral, spark: []
            )
        }

        let spark = normalizedSpark(value: value, series: series)
        let decimals = kind == .respiratory ? 1 : 0
        let valueText = EditorialSleepFormat.fixed(value, decimals: decimals)
        guard let delta = delta(value: value, spark: spark) else {
            return EditorialSleepVital(id: id, name: name, valueText: valueText, unit: unit,
                                       deltaText: "Baseline", tone: .neutral, spark: spark)
        }

        let roundedDelta = Int(delta.rounded())
        let text: String
        let tone: EditorialSleepTone

        switch kind {
        case .restingHr:
            if roundedDelta == 0 {
                text = "Baseline"; tone = .neutral
            } else {
                text = EditorialSleepFormat.signedDeltaText(delta, decimals: 0)
                tone = roundedDelta < 0 ? .good : .bad
            }
        case .hrv:
            if roundedDelta == 0 {
                text = "Baseline"; tone = .neutral
            } else {
                text = EditorialSleepFormat.signedDeltaText(delta, decimals: 0)
                tone = roundedDelta > 0 ? .good : .bad
            }
        case .respiratory:
            let tenths = Int((delta * 10).rounded())
            if tenths == 0 {
                text = "Baseline"; tone = .neutral
            } else {
                text = EditorialSleepFormat.signedDeltaText(delta, decimals: 1)
                tone = .neutral
            }
        case .consistency:
            if roundedDelta == 0 {
                text = "Baseline"; tone = .neutral
            } else {
                text = EditorialSleepFormat.signedDeltaText(delta, decimals: 0)
                tone = abs(roundedDelta) < 2 ? .neutral : (roundedDelta > 0 ? .good : .bad)
            }
        }

        return EditorialSleepVital(id: id, name: name, valueText: valueText, unit: unit,
                                   deltaText: text, tone: tone, spark: spark)
    }

    /// The 14-day sparkline should end on the selected night's value. If the series stopped a
    /// day earlier (e.g. the selected value came from a session row), append it and trim to 14.
    private static func normalizedSpark(value: Double, series: [Double]) -> [Double] {
        var spark = Array(series.suffix(14))
        if spark.isEmpty {
            return [value]
        }
        if abs((spark.last ?? value) - value) > 1e-9 {
            spark.append(value)
            if spark.count > 14 { spark.removeFirst() }
        }
        return spark
    }

    /// Raw delta against the mean of the previous nights in the sparkline (the current night is
    /// excluded so a strong night doesn't lift its own baseline).
    static func delta(value: Double, spark: [Double]) -> Double? {
        guard spark.count >= 2 else { return nil }
        let baseline = Array(spark.dropLast())
        guard let mean = EditorialMath.mean(baseline) else { return nil }
        return value - mean
    }
}

// MARK: - Pure builder from upstream SleepModel

enum EditorialSleepBuilder {
    /// Build all browsable nights (newest first) from the same repository snapshot `SleepView` uses.
    static func build(inputs: SleepModelInputs, excludedSleepStarts: Set<Int> = []) -> [EditorialSleepNight] {
        let navSessions = inputs.allSessions.isEmpty ? inputs.sleeps : inputs.allSessions
        let navDays = SleepModel.navDays(navSessions: navSessions)
        guard !navDays.isEmpty else { return [] }

        let chronologicalGroups = Array(navDays.reversed())
        var napByDay: [String: Double] = [:]
        for group in navDays {
            let mainStarts = Set(SleepView.mainNightGroup(
                group,
                habitualMidsleepSec: inputs.habitualMidsleepSec
            ).map(\.startTs))
            let includedNapMin = group
                .filter { !mainStarts.contains($0.startTs) && !excludedSleepStarts.contains($0.startTs) }
                .reduce(0) { total, block in
                    total + SleepView.decodedAsleepMinutes(
                        block.stagesJSON,
                        effectiveStartTs: block.effectiveStartTs
                    )
                }
            if let last = group.last {
                let dayKey = Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval(last.endTs)))
                napByDay[dayKey] = includedNapMin
            }
        }
        let sortedDays = inputs.days.sorted { $0.day < $1.day }
        let sortedSleeps = inputs.sleeps.sorted { $0.endTs < $1.endTs }

        var dayCursor = 0
        var sleepCursor = 0
        var recentAwake: [Double] = []
        var builtChronological: [EditorialSleepNight] = []

        for group in chronologicalGroups {
            guard let last = group.last else { continue }
            let dayKey = Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval(last.endTs)))
            let visibleMainGroup = SleepView.mainNightGroup(
                group,
                habitualMidsleepSec: inputs.habitualMidsleepSec
            )
            let visibleMainGroupStarts = Set(visibleMainGroup.map(\.startTs))
            let includedMainGroup = visibleMainGroup.filter { !excludedSleepStarts.contains($0.startTs) }

            while dayCursor < sortedDays.count && sortedDays[dayCursor].day <= dayKey {
                dayCursor += 1
            }
            let prefixDays = Array(sortedDays[0..<dayCursor])
            let day = prefixDays.last(where: { $0.day == dayKey })
            let baselineDays = Array(prefixDays.filter { $0.day < dayKey }.suffix(14))

            while sleepCursor < sortedSleeps.count &&
                    Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval(sortedSleeps[sleepCursor].endTs))) <= dayKey {
                sleepCursor += 1
            }
            let recentSleeps = Array(sortedSleeps[max(0, sleepCursor - 30)..<sleepCursor])

            let night: Night
            var hasTimeline = false
            if let merged = SleepModel.mergeDay(includedMainGroup,
                                                       habitualMidsleepSec: inputs.habitualMidsleepSec,
                                                       motionByStart: inputs.motionByStart) {
                night = merged
                hasTimeline = (merged.realSegments?.count ?? 0) >= 2
            } else if let stub = SleepView.stubDaySession(visibleMainGroup,
                                                           habitualMidsleepSec: inputs.habitualMidsleepSec) {
                night = Night(session: stub,
                              stages: Stages(awake: 0, light: 0, deep: 0, rem: 0),
                              sourceBlocks: visibleMainGroup,
                              habitualMidsleepSec: inputs.habitualMidsleepSec)
            } else {
                continue
            }

            let hasStages = night.stages.asleep > 0
            if !hasStages { hasTimeline = false }

            let ledger = SleepModel.debtLedger(days: prefixDays, napSleepMinByDay: napByDay)
            let needMin = ledger.needMin

            let segments: [EditorialSleepSegment]
            if hasTimeline, let real = night.realSegments {
                segments = real.sorted { $0.start < $1.start }.enumerated().compactMap { segIdx, iv in
                    let start = max(0, iv.start)
                    let end = max(start, iv.end)
                    guard end - start > 0.01 else { return nil }
                    return EditorialSleepSegment(id: segIdx, stage: iv.stage, start: start, end: end)
                }
            } else {
                segments = []
            }
            if segments.count < 2 {
                hasTimeline = false
            }
            let timelineDuration = segments.map(\.end).max() ?? 0

            let stages = hasStages
                ? EditorialStageTotals(deep: night.stages.deep, rem: night.stages.rem,
                                       light: night.stages.light, awake: night.stages.awake)
                : .zero

            let typicalDeep = SleepModel.typicalStageMin(days: baselineDays, \.deepMin)
            let typicalRem = SleepModel.typicalStageMin(days: baselineDays, \.remMin)
            let typicalLight = SleepModel.typicalStageMin(days: baselineDays, \.lightMin)
            let typicalAwake = EditorialMath.mean(Array(recentAwake.suffix(14)))
            let typicalTotals: EditorialStageTotals?
            if let typicalDeep, let typicalRem, let typicalLight {
                typicalTotals = EditorialStageTotals(
                    deep: typicalDeep,
                    rem: typicalRem,
                    light: typicalLight,
                    awake: typicalAwake ?? 0
                )
            } else {
                typicalTotals = nil
            }

            let asleepMin = hasStages ? night.stages.asleep : 0
            let inBedMin = hasStages
                ? night.stages.total
                : max(0, Double(night.session.endTs - night.session.effectiveStartTs) / 60.0)

            let performancePct: Int? = {
                guard let day else { return nil }
                if let imported = inputs.importedSleep[dayKey]?.performancePct {
                    return Int(imported.rounded())
                }
                return AnalyticsEngine.Rest.composite(daily: day).map { Int($0.rounded()) }
            }()

            let efficiencyPct: Int? = {
                let raw = day?.efficiency ?? night.session.efficiency
                guard let raw else { return nil }
                let pct = raw <= 1.0 ? raw * 100 : raw
                return Int(pct.rounded())
            }()

            // Night vitals: 14-day spark ending on this night; missing values stay honest.
            let sparkDays = Array(prefixDays.suffix(14))
            let rhrValue: Double? = day?.restingHr.map(Double.init) ?? night.session.restingHr.map(Double.init)
            let rhrSeries = sparkDays.compactMap { $0.restingHr.map(Double.init) }
            let hrvValue: Double? = day?.avgHrv ?? night.session.avgHrv
            let hrvSeries = sparkDays.compactMap(\.avgHrv)
            let respValue: Double? = day?.respRateBpm
            let respSeries = sparkDays.compactMap(\.respRateBpm)
            let consMetric = SleepModel.consistencySeries(days: prefixDays, sleeps: recentSleeps,
                                                          importedSleep: inputs.importedSleep)
            let consSeries = Array(consMetric.series.suffix(14))
            let missingNote = (hasStages && !hasTimeline) ? "Not in import" : "No reading"

            let rhrVital = EditorialSleepVitals.make(
                id: "rhr", name: "Resting HR", value: rhrValue, series: rhrSeries,
                unit: "bpm", kind: .restingHr, missingNote: missingNote
            )
            let hrvVital = EditorialSleepVitals.make(
                id: "hrv", name: "Avg HRV", value: hrvValue, series: hrvSeries,
                unit: "ms", kind: .hrv, missingNote: missingNote
            )
            let respVital = EditorialSleepVitals.make(
                id: "resp", name: "Resp. rate", value: respValue, series: respSeries,
                unit: "/min", kind: .respiratory, missingNote: missingNote
            )
            let consVital = EditorialSleepVitals.make(
                id: "consistency", name: "Consistency", value: consMetric.latest, series: consSeries,
                unit: "%", kind: .consistency, missingNote: missingNote
            )

            let hrvDelta: Double? = {
                guard let hrvValue else { return nil }
                let spark = Array((hrvSeries.isEmpty ? [hrvValue] : hrvSeries).suffix(14))
                var normalized = spark
                if abs((normalized.last ?? hrvValue) - hrvValue) > 1e-9 {
                    normalized.append(hrvValue)
                    if normalized.count > 14 { normalized.removeFirst() }
                }
                return EditorialSleepVitals.delta(value: hrvValue, spark: normalized)
            }()

            let verdict = EditorialSleepVerdict.make(
                hasStages: hasStages, hasTimeline: hasTimeline,
                asleepMin: asleepMin, needMin: needMin,
                deepMin: stages.deep, remMin: stages.rem,
                typicalDeepMin: typicalDeep, typicalRemMin: typicalRem,
                performancePct: performancePct, hrvDelta: hrvDelta
            )

            let trendValues: [Double] = {
                return SleepModel.durationTrendPoints(days: prefixDays).map(\.value)
            }()
            let trendAvgLabel: String? = EditorialMath.mean(trendValues).map {
                EditorialSleepFormat.hoursMinutes($0 * 60)
            }
            let trend = EditorialSleepTrend(values: trendValues,
                                            averageLabel: trendAvgLabel,
                                            needHours: needMin / 60.0)

            let debtBars = ledger.nights.map { n in
                EditorialSleepDebtBar(id: n.day, dayKey: n.day, deltaMin: n.deltaMin, isCurrent: n.day == dayKey)
            }
            let debtAvg = EditorialMath.mean(ledger.nights.map(\.sleptMin)).map(EditorialSleepFormat.hoursMinutes) ?? "—"
            let underCount = ledger.nights.filter { $0.sleptMin < ledger.needMin - 0.5 }.count
            let underText = ledger.nights.isEmpty
                ? "No nights yet"
                : "\(underCount) of \(ledger.nights.count) nights under need"
            let debt = EditorialSleepDebtSummary(
                headline: EditorialSleepFormat.hoursMinutes(ledger.magnitudeMin),
                isInDebt: ledger.isDebt,
                needMin: needMin,
                averageLabel: debtAvg,
                underNeedText: underText,
                bars: debtBars,
                nightCount: ledger.nightCount
            )

            let onsetTs = night.session.effectiveStartTs
            let wakeTs = night.session.endTs
            let upper = EditorialSleepFormat.upperDateLabel(for: dayKey)
            let naps = group
                .filter { !visibleMainGroupStarts.contains($0.startTs) }
                .sorted { $0.effectiveStartTs < $1.effectiveStartTs }
                .map { block in
                    let asleep = SleepView.decodedAsleepMinutes(
                        block.stagesJSON,
                        effectiveStartTs: block.effectiveStartTs
                    )
                    let correction = block.deviceId?.hasSuffix("-noop") == true && !block.userEdited
                        ? EditorialSleepCorrection(
                            detectedStartTs: block.startTs,
                            startTs: block.effectiveStartTs,
                            endTs: block.endTs,
                            label: String(localized: "Nap · \(EditorialSleepFormat.clockRange(from: block.effectiveStartTs, to: block.endTs))"),
                            asleepMin: asleep > 0 ? asleep : nil,
                            isIncluded: !excludedSleepStarts.contains(block.startTs)
                        )
                        : nil
                    return EditorialSleepNap(
                        id: String(block.startTs),
                        startTs: block.effectiveStartTs,
                        windowLabel: EditorialSleepFormat.clockRange(
                            from: block.effectiveStartTs,
                            to: block.endTs
                        ),
                        asleepMin: asleep > 0 ? asleep : nil,
                        correction: correction,
                        isIncluded: !excludedSleepStarts.contains(block.startTs)
                    )
                }

            var built = EditorialSleepNight(
                dayKey: dayKey,
                upperDateLabel: upper,
                onsetTs: onsetTs,
                wakeTs: wakeTs,
                onsetLabel: EditorialSleepFormat.clockLabel(for: onsetTs),
                wakeLabel: EditorialSleepFormat.clockLabel(for: wakeTs),
                asleepMin: asleepMin,
                naps: naps,
                inBedMin: inBedMin,
                needMin: needMin,
                efficiencyPct: efficiencyPct,
                performancePct: performancePct,
                hasStages: hasStages,
                hasTimeline: hasTimeline,
                stageTotals: stages,
                typicalTotals: typicalTotals,
                segments: segments,
                timelineDuration: timelineDuration,
                verdict: verdict,
                vitals: [rhrVital, hrvVital, respVital, consVital],
                debt: debt,
                trend: trend
            )
            built.mainCorrections = group
                .filter { visibleMainGroupStarts.contains($0.startTs) }
                .filter { $0.deviceId?.hasSuffix("-noop") == true && !$0.userEdited }
                .sorted { $0.effectiveStartTs < $1.effectiveStartTs }
                .map { block in
                    let asleep = SleepView.decodedAsleepMinutes(
                        block.stagesJSON,
                        effectiveStartTs: block.effectiveStartTs
                    )
                    return EditorialSleepCorrection(
                        detectedStartTs: block.startTs,
                        startTs: block.effectiveStartTs,
                        endTs: block.endTs,
                        label: String(localized: "Main sleep · \(EditorialSleepFormat.clockRange(from: block.effectiveStartTs, to: block.endTs))"),
                        asleepMin: asleep > 0 ? asleep : nil,
                        isIncluded: !excludedSleepStarts.contains(block.startTs)
                    )
                }
            builtChronological.append(built)
            if hasStages {
                recentAwake.append(night.stages.awake)
            }
        }

        return Array(builtChronological.reversed())
    }
}

// MARK: - Demo segment helper (shared with demo nights)

enum EditorialSleepSegments {
    /// Lay out weighted stage runs scaled to per-stage totals (matching the approved mockup's
    /// hypnogram pattern). Returns segments in seconds from onset.
    static func make(pattern: [(SleepStage, Double)],
                     totals: EditorialStageTotals) -> (segments: [EditorialSleepSegment], duration: Double) {
        var weights: [SleepStage: Double] = [:]
        for (stage, weight) in pattern {
            weights[stage, default: 0] += weight
        }
        var cursor: Double = 0
        var out: [EditorialSleepSegment] = []
        for (stage, weight) in pattern {
            let totalWeight = weights[stage] ?? 0
            guard totalWeight > 0 else { continue }
            let duration = totals.minutes(for: stage) * (weight / totalWeight) * 60.0
            guard duration > 0.01 else { continue }
            out.append(EditorialSleepSegment(id: out.count, stage: stage, start: cursor, end: cursor + duration))
            cursor += duration
        }
        return (out, cursor)
    }
}
#endif
