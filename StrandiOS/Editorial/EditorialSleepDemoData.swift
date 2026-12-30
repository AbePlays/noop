#if os(iOS)
import Foundation
import StrandDesign
import StrandAnalytics

/// Deterministic sample nights for the Editorial Sleep tab's dummy-data mode.
///
/// Mirrors the approved mockup: the newest night is a full, restorative night with a real
/// timeline; the one before is short with a dipped HRV; the third is an imported totals-only
/// night (no hypnogram, missing RHR/HRV). Older nights derive from the demo summaries.
enum EditorialSleepDemoData {
    private static let typical = EditorialStageTotals(deep: 88, rem: 94, light: 276, awake: 24)
    private static let needMin: Double = 480

    private static let goodTrend: [Double] = [
        6.8, 7.2, 7.4, 6.5, 7.1, 7.6, 7.0, 6.7, 7.3, 7.5,
        7.1, 6.9, 7.2, 6.6, 7.4, 7.3, 7.0, 7.5, 6.9, 7.8,
        6.7, 7.2, 7.3, 7.1, 6.8, 7.4, 7.2, 5.9, 7.0, 7.7
    ]

    private static let goodPattern: [(SleepStage, Double)] = [
        (.awake, 0.2), (.light, 0.8), (.deep, 3.0), (.light, 0.8), (.deep, 2.8), (.light, 0.8),
        (.rem, 1.0), (.light, 0.8), (.awake, 0.4), (.light, 1.0), (.deep, 2.4), (.light, 1.0),
        (.rem, 2.2), (.light, 1.0), (.deep, 1.8), (.light, 1.0), (.rem, 2.6), (.light, 1.2),
        (.rem, 2.0), (.light, 1.0), (.awake, 0.3), (.light, 1.2), (.awake, 0.7)
    ]

    private static let shortPattern: [(SleepStage, Double)] = [
        (.awake, 0.4), (.light, 0.8), (.deep, 2.2), (.light, 0.7), (.awake, 0.4), (.light, 0.9),
        (.deep, 1.8), (.light, 0.8), (.rem, 1.2), (.light, 0.8), (.awake, 0.8), (.light, 1.0),
        (.rem, 1.6), (.light, 0.9), (.awake, 0.6), (.light, 1.0), (.rem, 1.4), (.light, 1.0),
        (.awake, 1.4)
    ]

    private static let customPattern: [(SleepStage, Double)] = [
        (.awake, 0.3), (.light, 0.9), (.deep, 2.4), (.light, 0.8), (.rem, 1.1), (.light, 1.0),
        (.deep, 1.6), (.light, 0.9), (.awake, 0.4), (.light, 1.1), (.rem, 1.8), (.light, 1.0),
        (.deep, 1.4), (.light, 1.0), (.rem, 2.0), (.light, 1.1), (.awake, 0.5), (.light, 1.0),
        (.rem, 1.8), (.awake, 0.8)
    ]

    static func generate(summaries: [DaySummary]) -> [EditorialSleepNight] {
        guard !summaries.isEmpty else { return [] }
        let count = summaries.count
        var chronological: [EditorialSleepNight] = []
        chronological.reserveCapacity(count)

        for (i, summary) in summaries.enumerated() {
            if i == count - 1 {
                chronological.append(goodNight(summary: summary, dayKeys: summaries.map(\.dayKey)))
            } else if i == count - 2 {
                chronological.append(shortNight(summary: summary, dayKeys: summaries.map(\.dayKey)))
            } else if i == count - 3 {
                chronological.append(importedNight(summary: summary, dayKeys: summaries.map(\.dayKey)))
            } else {
                chronological.append(olderNight(index: i, summaries: summaries))
            }
        }
        return Array(chronological.reversed())
    }

    /// Day keys whose demo night is an imported summary (mirrors `generate(summaries:)`).
    static func importedDayKeys(summaries: [DaySummary]) -> Set<String> {
        guard summaries.count >= 3 else { return [] }
        return [summaries[summaries.count - 3].dayKey]
    }

    // MARK: - Featured nights (approved mockup)

    private static func goodNight(summary: DaySummary, dayKeys: [String]) -> EditorialSleepNight {
        let dayStart = startOfDay(for: summary.dayKey)
        let onsetTs = timestamp(dayStart: dayStart, minutes: -42)        // 23:18 previous day
        let wakeTs = timestamp(dayStart: dayStart, minutes: 7 * 60 + 24) // 07:24
        let totals = EditorialStageTotals(deep: 102, rem: 99, light: 261, awake: 24)
        let built = EditorialSleepSegments.make(pattern: goodPattern, totals: totals)

        // Chosen so the derived "vs typical" deltas match the approved mockup:
        // RHR −2, HRV +13, Resp baseline, Consistency +4.
        let rhrSpark = [56, 55, 54, 57, 53, 55, 54, 56, 53, 52, 54, 53, 54, 52].map(Double.init)
        let hrvSpark: [Double] = [55, 58, 60, 54, 57, 62, 59, 56, 61, 58, 58, 60, 56, 71]
        let respSpark: [Double] = [14.5, 14.7, 14.6, 14.4, 14.6, 14.8, 14.5, 14.6, 14.4, 14.7, 14.6, 14.5, 14.7, 14.6]
        let consSpark: [Double] = [76, 78, 74, 79, 75, 77, 80, 78, 76, 79, 81, 80, 81, 82]

        let deltas: [Double] = [10, -18, 6, -12, 15, -30, -8, 12, -22, 9, -5, 4, 21, -18]
        let debt = mockDebt(deltas: deltas, dayKeys: dayKeys,
                            averageLabel: "7h 24m", underText: "6 of 14 nights under 7h")
        let trendValues = goodTrend
        let verdict = EditorialSleepVerdict.make(
            hasStages: true, hasTimeline: true,
            asleepMin: totals.asleep, needMin: needMin,
            deepMin: totals.deep, remMin: totals.rem,
            typicalDeepMin: typical.deep, typicalRemMin: typical.rem,
            performancePct: 96, hrvDelta: rawDelta(hrvSpark)
        )

        return EditorialSleepNight(
            dayKey: summary.dayKey,
            upperDateLabel: summary.upperDateLabel,
            onsetTs: onsetTs,
            wakeTs: wakeTs,
            onsetLabel: EditorialSleepFormat.clockLabel(for: onsetTs),
            wakeLabel: EditorialSleepFormat.clockLabel(for: wakeTs),
            asleepMin: totals.asleep,
            naps: [],
            inBedMin: totals.total,
            needMin: needMin,
            efficiencyPct: 95,
            performancePct: 96,
            hasStages: true,
            hasTimeline: true,
            stageTotals: totals,
            typicalTotals: typical,
            segments: built.segments,
            timelineDuration: built.duration,
            verdict: verdict,
            vitals: makeVitals(rhr: rhrSpark, hrv: hrvSpark, resp: respSpark, cons: consSpark, missingNote: "No reading"),
            debt: debt,
            trend: trend(values: trendValues, need: needMin)
        )
    }

    private static func shortNight(summary: DaySummary, dayKeys: [String]) -> EditorialSleepNight {
        let dayStart = startOfDay(for: summary.dayKey)
        let onsetTs = timestamp(dayStart: dayStart, minutes: 54)         // 00:54
        let wakeTs = timestamp(dayStart: dayStart, minutes: 7 * 60 + 4)  // 07:04
        let totals = EditorialStageTotals(deep: 48, rem: 64, light: 206, awake: 52)
        let built = EditorialSleepSegments.make(pattern: shortPattern, totals: totals)

        // Derived deltas match the approved mockup: RHR +3, HRV −12, Resp +0.2, Consistency −10.
        let rhrSpark = [54, 56, 55, 53, 55, 54, 57, 56, 53, 55, 54, 52, 54, 57].map(Double.init)
        let hrvSpark: [Double] = [61, 59, 57, 60, 58, 56, 59, 61, 55, 58, 57, 54, 59, 46]
        let respSpark: [Double] = [14.6, 14.8, 14.7, 14.5, 14.9, 14.7, 14.6, 14.8, 14.7, 14.5, 14.8, 14.7, 14.7, 14.9]
        let consSpark: [Double] = [82, 80, 78, 81, 79, 77, 80, 78, 76, 79, 77, 75, 78, 68]

        let deltas: [Double] = [10, -18, 6, -12, 15, -30, -8, 12, -22, 9, -5, 4, -39, -137]
        let debt = mockDebt(deltas: deltas, dayKeys: dayKeys,
                            averageLabel: "7h 12m", underText: "8 of 14 nights under 7h")
        let trendValues = Array(goodTrend.prefix(29)) + [5.3]
        let napStartTs = timestamp(dayStart: dayStart, minutes: 14 * 60 + 10)
        let napEndTs = timestamp(dayStart: dayStart, minutes: 14 * 60 + 35)
        let verdict = EditorialSleepVerdict.make(
            hasStages: true, hasTimeline: true,
            asleepMin: totals.asleep, needMin: needMin,
            deepMin: totals.deep, remMin: totals.rem,
            typicalDeepMin: typical.deep, typicalRemMin: typical.rem,
            performancePct: 66, hrvDelta: rawDelta(hrvSpark)
        )

        return EditorialSleepNight(
            dayKey: summary.dayKey,
            upperDateLabel: summary.upperDateLabel,
            onsetTs: onsetTs,
            wakeTs: wakeTs,
            onsetLabel: EditorialSleepFormat.clockLabel(for: onsetTs),
            wakeLabel: EditorialSleepFormat.clockLabel(for: wakeTs),
            asleepMin: totals.asleep,
            naps: [
                EditorialSleepNap(
                    id: "demo-nap",
                    startTs: napStartTs,
                    windowLabel: EditorialSleepFormat.clockRange(from: napStartTs, to: napEndTs),
                    asleepMin: 25
                )
            ],
            inBedMin: totals.total,
            needMin: needMin,
            efficiencyPct: 86,
            performancePct: 66,
            hasStages: true,
            hasTimeline: true,
            stageTotals: totals,
            typicalTotals: typical,
            segments: built.segments,
            timelineDuration: built.duration,
            verdict: verdict,
            vitals: makeVitals(rhr: rhrSpark, hrv: hrvSpark, resp: respSpark, cons: consSpark, missingNote: "No reading"),
            debt: debt,
            trend: trend(values: trendValues, need: needMin)
        )
    }

    private static func importedNight(summary: DaySummary, dayKeys: [String]) -> EditorialSleepNight {
        let dayStart = startOfDay(for: summary.dayKey)
        let onsetTs = timestamp(dayStart: dayStart, minutes: -55)        // 23:05 previous day
        let wakeTs = timestamp(dayStart: dayStart, minutes: 6 * 60 + 46) // 06:46
        let totals = EditorialStageTotals(deep: 74, rem: 87, light: 254, awake: 46)

        // Derived deltas match the approved mockup: Resp baseline, Consistency −1.
        let respSpark: [Double] = [14.6, 14.8, 14.7, 14.5, 14.7, 14.9, 14.6, 14.7, 14.5, 14.8, 14.7, 14.6, 14.8, 14.7]
        let consSpark: [Double] = [78, 77, 75, 80, 78, 79, 77, 78, 76, 78, 79, 77, 82, 77]

        let deltas: [Double] = [10, -18, 6, -12, 15, -30, -8, 12, -22, 9, -5, 4, 21, -65]
        let debt = mockDebt(deltas: deltas, dayKeys: dayKeys,
                            averageLabel: "7h 22m", underText: "6 of 14 nights under 7h")
        let trendValues = Array(goodTrend.prefix(29)) + [6.92]
        let verdict = EditorialSleepVerdict.make(
            hasStages: true, hasTimeline: false,
            asleepMin: totals.asleep, needMin: needMin,
            deepMin: totals.deep, remMin: totals.rem,
            typicalDeepMin: typical.deep, typicalRemMin: typical.rem,
            performancePct: 86, hrvDelta: nil
        )

        return EditorialSleepNight(
            dayKey: summary.dayKey,
            upperDateLabel: summary.upperDateLabel,
            onsetTs: onsetTs,
            wakeTs: wakeTs,
            onsetLabel: EditorialSleepFormat.clockLabel(for: onsetTs),
            wakeLabel: EditorialSleepFormat.clockLabel(for: wakeTs),
            asleepMin: totals.asleep,
            naps: [],
            inBedMin: totals.total,
            needMin: needMin,
            efficiencyPct: 90,
            performancePct: 86,
            hasStages: true,
            hasTimeline: false,
            stageTotals: totals,
            typicalTotals: typical,
            segments: [],
            timelineDuration: 0,
            verdict: verdict,
            vitals: makeVitals(rhr: nil, hrv: nil, resp: respSpark, cons: consSpark, missingNote: "Not in import"),
            debt: debt,
            trend: trend(values: trendValues, need: needMin)
        )
    }

    // MARK: - Older nights derived from the demo summaries

    private static func olderNight(index i: Int, summaries: [DaySummary]) -> EditorialSleepNight {
        let summary = summaries[i]
        let sleep = summary.sleep
        let asleep = sleep?.totalMinutes ?? 420
        let deep = sleep?.deepMinutes ?? asleep * 0.20
        let rem = sleep?.remMinutes ?? asleep * 0.20
        let light = sleep?.lightMinutes ?? max(0, asleep - deep - rem)
        let awake = sleep?.wakeMinutes ?? 28
        let totals = EditorialStageTotals(deep: deep, rem: rem, light: light, awake: awake)
        let built = EditorialSleepSegments.make(pattern: customPattern, totals: totals)

        let dayStart = startOfDay(for: summary.dayKey)
        let onsetLabel = sleep?.onsetTimeLabel ?? "23:30"
        let wakeLabel = sleep?.wakeTimeLabel ?? "06:50"
        let onsetTs = onsetTimestamp(dayStart: dayStart, label: onsetLabel)
        let wakeTs = wakeTimestamp(dayStart: dayStart, label: wakeLabel)

        let start = max(0, i - 13)
        let slice = summaries[start...i]
        let rhrSpark = slice.compactMap { $0.signals[.rhr]?.value }
        let hrvSpark = slice.compactMap { $0.signals[.hrv]?.value }
        let respSpark = slice.compactMap { $0.signals[.respRate]?.value }
        let consSpark: [Double] = (start...i).map { idx in
            70.0 + Double((idx * 7 + 3) % 11)
        }

        let eff = sleep?.efficiencyPct ?? 88
        let perf = max(45, min(98, Int((asleep / needMin * 100).rounded()) + 4))
        let verdict = EditorialSleepVerdict.make(
            hasStages: true, hasTimeline: true,
            asleepMin: asleep, needMin: needMin,
            deepMin: deep, remMin: rem,
            typicalDeepMin: typical.deep, typicalRemMin: typical.rem,
            performancePct: perf, hrvDelta: rawDelta(hrvSpark)
        )

        let dayKeys = summaries.map(\.dayKey)
        let bars: [EditorialSleepDebtBar] = (start...i).map { idx in
            let slept = summaries[idx].sleep?.totalMinutes ?? asleep
            return EditorialSleepDebtBar(
                id: dayKeys[idx],
                dayKey: dayKeys[idx],
                deltaMin: slept - needMin,
                isCurrent: idx == i
            )
        }
        let sleptValues = (start...i).map { summaries[$0].sleep?.totalMinutes ?? asleep }
        let ledger = SleepDebt.ledger(
            series: bars.map { (day: $0.dayKey, totalSleepMin: needMin + $0.deltaMin) },
            needHours: needMin / 60
        )
        let avg = EditorialMath.mean(sleptValues).map(EditorialSleepFormat.hoursMinutes) ?? "—"
        let under = sleptValues.filter { $0 < needMin - 0.5 }.count
        let debt = EditorialSleepDebtSummary(
            headline: EditorialSleepFormat.hoursMinutes(ledger.magnitudeMin),
            isInDebt: ledger.isDebt,
            needMin: needMin,
            averageLabel: avg,
            underNeedText: "\(under) of \(sleptValues.count) nights under need",
            bars: bars,
            nightCount: ledger.nightCount
        )

        let trendValues = summaries.prefix(i + 1).suffix(30).compactMap { item -> Double? in
            guard let minutes = item.sleep?.totalMinutes else { return nil }
            return minutes / 60.0
        }

        return EditorialSleepNight(
            dayKey: summary.dayKey,
            upperDateLabel: summary.upperDateLabel,
            onsetTs: onsetTs,
            wakeTs: wakeTs,
            onsetLabel: EditorialSleepFormat.clockLabel(for: onsetTs),
            wakeLabel: EditorialSleepFormat.clockLabel(for: wakeTs),
            asleepMin: asleep,
            naps: [],
            inBedMin: asleep + awake,
            needMin: needMin,
            efficiencyPct: eff,
            performancePct: perf,
            hasStages: true,
            hasTimeline: true,
            stageTotals: totals,
            typicalTotals: typical,
            segments: built.segments,
            timelineDuration: built.duration,
            verdict: verdict,
            vitals: makeVitals(rhr: rhrSpark, hrv: hrvSpark, resp: respSpark, cons: consSpark, missingNote: "No reading"),
            debt: debt,
            trend: trend(values: trendValues, need: needMin)
        )
    }

    // MARK: - Helpers

    private static func makeVitals(
        rhr: [Double]?,
        hrv: [Double]?,
        resp: [Double]?,
        cons: [Double]?,
        missingNote: String
    ) -> [EditorialSleepVital] {
        [
            EditorialSleepVitals.make(id: "rhr", name: "Resting HR", value: rhr?.last, series: rhr ?? [],
                                      unit: "bpm", kind: .restingHr, missingNote: missingNote),
            EditorialSleepVitals.make(id: "hrv", name: "Avg HRV", value: hrv?.last, series: hrv ?? [],
                                      unit: "ms", kind: .hrv, missingNote: missingNote),
            EditorialSleepVitals.make(id: "resp", name: "Resp. rate", value: resp?.last, series: resp ?? [],
                                      unit: "/min", kind: .respiratory, missingNote: missingNote),
            EditorialSleepVitals.make(id: "consistency", name: "Consistency", value: cons?.last, series: cons ?? [],
                                      unit: "%", kind: .consistency, missingNote: missingNote)
        ]
    }

    private static func rawDelta(_ spark: [Double]) -> Double? {
        guard let value = spark.last else { return nil }
        return EditorialSleepVitals.delta(value: value, spark: spark)
    }

    private static func trend(values: [Double], need: Double) -> EditorialSleepTrend {
        let avg = EditorialMath.mean(values).map { EditorialSleepFormat.hoursMinutes($0 * 60) }
        return EditorialSleepTrend(values: values, averageLabel: avg, needHours: need / 60.0)
    }

    private static func mockDebt(
        deltas: [Double],
        dayKeys: [String],
        averageLabel: String,
        underText: String
    ) -> EditorialSleepDebtSummary {
        let take = min(deltas.count, dayKeys.count)
        let keys = Array(dayKeys.suffix(take))
        let values = Array(deltas.suffix(take))
        let bars = zip(keys, values).enumerated().map { idx, pair in
            EditorialSleepDebtBar(
                id: pair.0,
                dayKey: pair.0,
                deltaMin: pair.1,
                isCurrent: idx == take - 1
            )
        }
        let ledgerInput: [(day: String, totalSleepMin: Double?)] = zip(keys, values).map { dayKey, delta in
            (day: dayKey, totalSleepMin: needMin + delta)
        }
        let ledger = SleepDebt.ledger(series: ledgerInput, needHours: needMin / 60)
        return EditorialSleepDebtSummary(
            headline: EditorialSleepFormat.hoursMinutes(ledger.magnitudeMin),
            isInDebt: ledger.isDebt,
            needMin: needMin,
            averageLabel: averageLabel,
            underNeedText: underText,
            bars: bars,
            nightCount: ledger.nightCount
        )
    }

    private static func startOfDay(for dayKey: String) -> Date {
        if let date = EditorialSleepFormat.dayParser.date(from: dayKey) {
            return Calendar.current.startOfDay(for: date)
        }
        return Calendar.current.startOfDay(for: Date())
    }

    private static func timestamp(dayStart: Date, minutes: Int) -> Int {
        Int(dayStart.timeIntervalSince1970) + minutes * 60
    }

    private static func minutesFromMidnight(_ label: String) -> Int? {
        let parts = label.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return h * 60 + m
    }

    private static func onsetTimestamp(dayStart: Date, label: String) -> Int {
        let mins = minutesFromMidnight(label) ?? (23 * 60 + 30)
        let offset = mins >= 12 * 60 ? mins - 24 * 60 : mins
        return timestamp(dayStart: dayStart, minutes: offset)
    }

    private static func wakeTimestamp(dayStart: Date, label: String) -> Int {
        let mins = minutesFromMidnight(label) ?? (7 * 60)
        return timestamp(dayStart: dayStart, minutes: mins)
    }
}
#endif
