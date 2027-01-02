#if os(iOS)
import Foundation
import WhoopStore

/// Deterministic 30-day sample dataset for previewing all five Editorial × Swiss tabs
/// without pairing a WHOOP strap or touching SQLite.
///
/// Always stays in memory: journal additions/deletions while dummy mode is ON mutate
/// an in-memory overlay and never write to `noop-journal` or `WhoopStore`.
enum EditorialDemoData {
    static let storageKey = "editorial.demoDataEnabled"

    struct Dataset {
        let summaries: [DaySummary]                // oldest -> newest
        let rawSignals: [String: [SignalKey: Double]]
        let eventsByDay: [String: [TimelineEvent]]
        let workouts: [WorkoutRow]
        let dailyKcalByDay: [String: Double]
    }

    static func generate(endingOn anchor: Date = Date()) -> Dataset {
        let cal = Calendar.current
        let today = cal.startOfDay(for: anchor)
        let effortFactor = UnitPrefs.currentEffortDisplayFactor()
        let scaleMax = effortFactor < 0.5 ? "21" : "100"

        let shortFmt = DateFormatter()
        shortFmt.dateFormat = "EEE, MMM d"
        let upperFmt = DateFormatter()
        upperFmt.locale = Locale(identifier: "en_US_POSIX")
        upperFmt.dateFormat = "EEE d MMM"
        let weekdayFmt = DateFormatter()
        weekdayFmt.dateFormat = "EEEE"
        let keyFmt = DateFormatter()
        keyFmt.locale = Locale(identifier: "en_US_POSIX")
        keyFmt.dateFormat = "yyyy-MM-dd"

        // 30 days oldest -> newest, tuned so the latest 3 days showcase green (82), amber (64), and red (46).
        let hrvSeq: [Double] = [
            55, 57, 59, 53, 60, 62, 58, 54, 56, 61,
            63, 59, 57, 55, 60, 62, 58, 61, 57, 63,
            56, 60, 64, 54, 58, 52, 61, 47, 59, 68
        ]
        let rhrSeq: [Double] = [
            54, 54, 53, 55, 53, 52, 54, 55, 54, 53,
            52, 53, 54, 55, 53, 52, 53, 52, 54, 51,
            55, 53, 52, 54, 53, 55, 52, 58, 54, 51
        ]
        let sleepMinSeq: [Double] = [
            410, 434, 446, 392, 428, 456, 420, 405, 438, 452,
            426, 415, 432, 398, 445, 440, 422, 450, 414, 468,
            402, 432, 438, 426, 408, 444, 432, 352, 418, 462
        ]
        let respSeq: [Double] = [
            14.6, 14.7, 14.5, 14.8, 14.6, 14.4, 14.7, 14.8, 14.6, 14.5,
            14.6, 14.7, 14.5, 14.6, 14.5, 14.6, 14.5, 14.6, 14.8, 14.5,
            14.7, 14.4, 14.6, 14.7, 14.5, 14.6, 14.4, 15.4, 14.9, 14.6
        ]
        let tempSeq: [Double] = [
            0.0, -0.1, 0.1, 0.0, 0.2, 0.0, -0.1, 0.1, 0.0, 0.1,
            -0.1, 0.0, 0.1, -0.1, 0.0, 0.1, 0.0, -0.1, 0.1, 0.0,
            0.2, 0.0, -0.1, 0.1, 0.0, 0.1, -0.1, 0.4, 0.2, 0.1
        ]
        // Native 0-100 effort scale, converted via currentEffortDisplayFactor() below.
        let strain100Seq: [Double] = [
            42, 58, 48, 30, 62, 50, 35, 46, 66, 40,
            51, 55, 36, 32, 60, 48, 44, 54, 34, 65,
            26, 52, 49, 39, 52, 31, 58, 70, 54, 20
        ]
        let recSeq: [Int] = [
            61, 66, 72, 51, 70, 78, 63, 55, 62, 74,
            77, 65, 60, 54, 71, 76, 64, 75, 59, 81,
            52, 68, 76, 58, 65, 53, 73, 46, 64, 82
        ]

        var summaries: [DaySummary] = []
        var rawSignals: [String: [SignalKey: Double]] = [:]
        var eventsByDay: [String: [TimelineEvent]] = [:]
        var workouts: [WorkoutRow] = []
        var dailyKcalByDay: [String: Double] = [:]

        // Seed 91 days of active calories so the 13-week heatmap is populated in demo mode.
        for offset in stride(from: -90, through: 0, by: 1) {
            let day = cal.date(byAdding: .day, value: offset, to: today)!
            let k = keyFmt.string(from: day)
            let cycle = abs((offset + 90) * 37 % 7)
            if cycle != 3 {
                dailyKcalByDay[k] = Double(240 + ((abs(offset) * 89) % 420))
            }
        }

        for i in 0..<30 {
            let dayOffset = i - 29
            guard let date = cal.date(byAdding: .day, value: dayOffset, to: today) else { continue }
            let dayKey = keyFmt.string(from: date)
            let dayTs = Int(date.timeIntervalSince1970)
            let dayOfYear = cal.ordinality(of: .day, in: .year, for: date)

            let hrv = hrvSeq[i]
            let rhr = rhrSeq[i]
            let sleepMin = sleepMinSeq[i]
            let resp = respSeq[i]
            let temp = tempSeq[i]
            let strainDisplay = strain100Seq[i] * effortFactor
            let rec = recSeq[i]

            let prior7Rec = i > 0 ? Array(recSeq[max(0, i - 7)..<i]) : []
            let recDelta7d: Int? = prior7Rec.isEmpty ? nil : rec - Int((Double(prior7Rec.reduce(0, +)) / Double(prior7Rec.count)).rounded())

            let prior14Hrv = i > 0 ? Array(hrvSeq[max(0, i - 14)..<i]) : []
            let hrvDelta = prior14Hrv.isEmpty ? nil : hrv - (prior14Hrv.reduce(0, +) / Double(prior14Hrv.count))

            let prior14Rhr = i > 0 ? Array(rhrSeq[max(0, i - 14)..<i]) : []
            let rhrDelta = prior14Rhr.isEmpty ? nil : rhr - (prior14Rhr.reduce(0, +) / Double(prior14Rhr.count))

            let prior14Resp = i > 0 ? Array(respSeq[max(0, i - 14)..<i]) : []
            let respDelta = prior14Resp.isEmpty ? nil : resp - (prior14Resp.reduce(0, +) / Double(prior14Resp.count))

            let effPct = max(80, min(95, 84 + (rec - 55) / 4))
            let deepMin = sleepMin * (rec >= 70 ? 0.22 : (rec >= 55 ? 0.18 : 0.14))
            let remMin = sleepMin * (rec >= 70 ? 0.21 : 0.17)
            let lightMin = max(0, sleepMin - deepMin - remMin)
            let wakeMin = sleepMin * Double(100 - effPct) / Double(effPct)

            let onsetStr = i == 29 ? "23:18" : (i == 28 ? "00:04" : (i == 27 ? "01:12" : "23:32"))
            let wakeStr = i == 29 ? "07:00" : (i == 28 ? "07:02" : (i == 27 ? "07:04" : "06:48"))

            let sleep = SleepBreakdown(
                totalMinutes: sleepMin,
                efficiencyPct: effPct,
                deepMinutes: deepMin,
                lightMinutes: lightMin,
                remMinutes: remMin,
                wakeMinutes: wakeMin,
                onsetTimeLabel: onsetStr,
                wakeTimeLabel: wakeStr,
                timelineSlices: demoHypnogram(deepRatio: deepMin / sleepMin, remRatio: remMin / sleepMin, wakeRatio: min(0.16, wakeMin / (sleepMin + wakeMin)))
            )

            var signals: [SignalKey: SignalReading] = [:]
            signals[.hrv] = SignalReading(
                key: .hrv,
                value: hrv,
                formattedValue: "\(Int(hrv.rounded()))",
                deltaText: hrvDelta.map { EditorialMath.formatSignedDelta($0, unit: "vs avg") },
                isFavorable: hrvDelta.map { abs($0) < 1 ? true : $0 > 0 }
            )
            signals[.rhr] = SignalReading(
                key: .rhr,
                value: rhr,
                formattedValue: "\(Int(rhr.rounded()))",
                deltaText: rhrDelta.map { EditorialMath.formatSignedDelta($0, unit: "vs avg") },
                isFavorable: rhrDelta.map { abs($0) < 0.8 ? true : $0 < 0 }
            )
            signals[.respRate] = SignalReading(
                key: .respRate,
                value: resp,
                formattedValue: String(format: "%.1f", resp),
                deltaText: respDelta.map { EditorialMath.formatSignedDelta($0, unit: "", decimals: 1) } ?? "Baseline",
                isFavorable: nil
            )
            signals[.skinTemp] = SignalReading(
                key: .skinTemp,
                value: temp,
                formattedValue: String(format: "%+.1f", temp),
                deltaText: "vs baseline",
                isFavorable: nil
            )
            signals[.strain] = SignalReading(
                key: .strain,
                value: strainDisplay,
                formattedValue: String(format: "%.1f", strainDisplay),
                deltaText: "of \(scaleMax)",
                isFavorable: nil
            )
            signals[.sleepDuration] = SignalReading(
                key: .sleepDuration,
                value: sleepMin / 60.0,
                formattedValue: EditorialMath.formatDuration(minutes: sleepMin),
                deltaText: "\(effPct)% eff",
                isFavorable: nil
            )

            rawSignals[dayKey] = [
                .hrv: hrv,
                .rhr: rhr,
                .sleepDuration: sleepMin / 60.0,
                .respRate: resp,
                .skinTemp: temp,
                .strain: strainDisplay
            ]

            let copy = EditorialMath.verdict(
                recoveryPct: rec,
                hrvDelta: hrvDelta,
                sleepMinutes: sleepMin
            )

            let summary = DaySummary(
                dayKey: dayKey,
                indexNumber: dayOfYear,
                shortDateLabel: shortFmt.string(from: date),
                upperDateLabel: upperFmt.string(from: date).uppercased(),
                weekdayLabel: weekdayFmt.string(from: date),
                recoveryPct: rec,
                recoveryDelta7d: recDelta7d,
                verdictLead: copy.lead,
                verdictEmphasis: copy.emphasis,
                brief: copy.brief,
                strainDisplay: strainDisplay,
                strainScaleMax: scaleMax,
                sleep: sleep,
                signals: signals
            )
            summaries.append(summary)

            // Build chronological events for the day.
            var events: [TimelineEvent] = [
                TimelineEvent(
                    id: "demo-sleep-\(dayKey)",
                    sortTimestamp: dayTs - 2520,
                    timeLabel: onsetStr,
                    kind: .sleep,
                    title: "Sleep · \(sleep.totalLabel)",
                    detail: sleep.summaryRangeLabel,
                    chips: [("Deep", sleep.deepLabel), ("REM", sleep.remLabel), ("Eff", "\(effPct)%")],
                    sleepBar: sleep,
                    deletableQuestion: nil
                ),
                TimelineEvent(
                    id: "demo-base-\(dayKey)",
                    sortTimestamp: dayTs + 7 * 3600,
                    timeLabel: wakeStr,
                    kind: .baseline,
                    title: "Morning Baseline",
                    detail: copy.brief,
                    chips: [("HRV", "\(Int(hrv))ms"), ("RHR", "\(Int(rhr))"), ("Resp", String(format: "%.1f", resp))],
                    sleepBar: nil,
                    deletableQuestion: nil
                )
            ]

            if i == 29 {
                let start = dayTs + 9 * 3600 + 900
                let durS = 34.0 * 60.0
                workouts.append(WorkoutRow(
                    startTs: start,
                    endTs: start + Int(durS),
                    sport: "Walking",
                    source: "whoop",
                    durationS: durS,
                    energyKcal: 185,
                    avgHr: 98,
                    maxHr: 112,
                    strain: 11.4,
                    distanceM: 2_800,
                    zonesJSON: #"{"z1":58,"z2":34,"z3":8,"z4":0,"z5":0}"#,
                    notes: nil,
                    steps: 3_620
                ))
                events.append(TimelineEvent(
                    id: "demo-w-\(dayKey)",
                    sortTimestamp: start,
                    timeLabel: "09:15",
                    kind: .workout,
                    title: "Walk · 34m",
                    detail: String(format: "Avg HR 98 bpm · peak 112 · +%.1f strain", 11.4 * effortFactor),
                    chips: [],
                    sleepBar: nil,
                    deletableQuestion: nil
                ))
            } else if i == 28 {
                let start = dayTs + 10 * 3600 + 1800
                let durS = 52.0 * 60.0
                workouts.append(WorkoutRow(
                    startTs: start,
                    endTs: start + Int(durS),
                    sport: "TraditionalStrengthTraining",
                    source: "lifting",
                    durationS: durS,
                    energyKcal: 360,
                    avgHr: 118,
                    maxHr: 149,
                    strain: 37.0,
                    distanceM: nil,
                    zonesJSON: #"{"z1":24,"z2":38,"z3":26,"z4":10,"z5":2}"#,
                    notes: "Strength",
                    steps: nil
                ))
                events.append(TimelineEvent(
                    id: "demo-w-\(dayKey)",
                    sortTimestamp: start,
                    timeLabel: "10:30",
                    kind: .workout,
                    title: "Strength · 52m",
                    detail: String(format: "Avg HR 118 bpm · peak 149 · +%.1f strain", 37.0 * effortFactor),
                    chips: [],
                    sleepBar: nil,
                    deletableQuestion: nil
                ))
                events.append(TimelineEvent(
                    id: "demo-j-\(dayKey)",
                    sortTimestamp: dayTs + 16 * 3600 + 1200,
                    timeLabel: "16:20",
                    kind: .journal,
                    title: "Sauna · 18 min",
                    detail: "Hydration + electrolytes logged",
                    chips: [],
                    sleepBar: nil,
                    deletableQuestion: "Sauna · 18 min"
                ))
            } else if i == 27 {
                let start = dayTs + 8 * 3600 + 2400
                let durS = 62.0 * 60.0
                workouts.append(WorkoutRow(
                    startTs: start,
                    endTs: start + Int(durS),
                    sport: "Running",
                    source: "whoop",
                    durationS: durS,
                    energyKcal: 690,
                    avgHr: 152,
                    maxHr: 171,
                    strain: 62.0,
                    distanceM: 10_200,
                    zonesJSON: #"{"z1":6,"z2":18,"z3":34,"z4":31,"z5":11}"#,
                    notes: "Long Run",
                    steps: 10_480
                ))
                events.append(TimelineEvent(
                    id: "demo-w-\(dayKey)",
                    sortTimestamp: start,
                    timeLabel: "08:40",
                    kind: .workout,
                    title: "Long Run · 1h 02m",
                    detail: String(format: "10.2 km · Avg HR 152 bpm · peak 171 · +%.1f strain", 62.0 * effortFactor),
                    chips: [],
                    sleepBar: nil,
                    deletableQuestion: nil
                ))
                events.append(TimelineEvent(
                    id: "demo-j-\(dayKey)",
                    sortTimestamp: dayTs + 21 * 3600 + 600,
                    timeLabel: "21:10",
                    kind: .journal,
                    title: "Late meal",
                    detail: "Possible drag on overnight RHR drop",
                    chips: [],
                    sleepBar: nil,
                    deletableQuestion: "Late meal"
                ))
            } else if i % 2 == 0 {
                let isRun = i % 4 == 0
                let start = dayTs + 17 * 3600 + 1800
                let durS = (isRun ? 41.0 : 48.0) * 60.0
                workouts.append(WorkoutRow(
                    startTs: start,
                    endTs: start + Int(durS),
                    sport: isRun ? "Running" : "TraditionalStrengthTraining",
                    source: isRun ? "whoop" : "manual",
                    durationS: durS,
                    energyKcal: isRun ? 480 : 320,
                    avgHr: isRun ? 148 : 116,
                    maxHr: isRun ? 168 : 142,
                    strain: isRun ? 44.0 : 34.0,
                    distanceM: isRun ? 7_000 : nil,
                    zonesJSON: isRun
                        ? #"{"z1":8,"z2":24,"z3":38,"z4":24,"z5":6}"#
                        : #"{"z1":28,"z2":40,"z3":24,"z4":8,"z5":0}"#,
                    notes: isRun ? nil : "Strength",
                    steps: isRun ? 7_150 : nil
                ))
                events.append(TimelineEvent(
                    id: "demo-w-\(dayKey)",
                    sortTimestamp: start,
                    timeLabel: "17:30",
                    kind: .workout,
                    title: isRun ? "Run · 41m" : "Strength · 48m",
                    detail: isRun
                        ? String(format: "7.0 km · Avg HR 148 bpm · +%.1f strain", 44.0 * effortFactor)
                        : String(format: "Avg HR 116 bpm · +%.1f strain", 34.0 * effortFactor),
                    chips: [],
                    sleepBar: nil,
                    deletableQuestion: nil
                ))
            }

            eventsByDay[dayKey] = events
        }

        return Dataset(
            summaries: summaries,
            rawSignals: rawSignals,
            eventsByDay: eventsByDay,
            workouts: workouts,
            dailyKcalByDay: dailyKcalByDay
        )
    }

    private static func demoHypnogram(deepRatio: Double, remRatio: Double, wakeRatio: Double) -> [StageSlice] {
        let w = max(0.04, wakeRatio)
        let d = max(0.10, deepRatio)
        let r = max(0.12, remRatio)
        let l = max(0.25, 1.0 - w - d - r)

        // Realistic 4-cycle night: deep early, REM longer toward morning.
        let pattern: [(StageSlice.Stage, Double)] = [
            (.wake, w * 0.35),
            (.light, l * 0.16),
            (.deep, d * 0.48),
            (.light, l * 0.18),
            (.rem, r * 0.14),
            (.light, l * 0.14),
            (.deep, d * 0.34),
            (.wake, w * 0.25),
            (.light, l * 0.20),
            (.rem, r * 0.24),
            (.light, l * 0.14),
            (.deep, d * 0.18),
            (.rem, r * 0.30),
            (.light, l * 0.18),
            (.rem, r * 0.32),
            (.wake, w * 0.40)
        ]

        let total = max(0.001, pattern.reduce(0) { $0 + $1.1 })
        return pattern.enumerated().map { idx, item in
            StageSlice(id: idx, stage: item.0, fraction: item.1 / total)
        }
    }
}
#endif
