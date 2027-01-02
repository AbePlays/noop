#if os(iOS)
import Foundation
import StrandAnalytics
import WhoopStore

// MARK: - Editorial Activity view models

enum EditorialActivityWindow: String, CaseIterable, Identifiable, Sendable {
    case today
    case d7
    case d30

    var id: String { rawValue }

    var label: String {
        switch self {
        case .today: return "TODAY"
        case .d7: return "7D"
        case .d30: return "30D"
        }
    }

    var kicker: String {
        switch self {
        case .today: return "Activity · Today"
        case .d7: return "Activity · Last 7 days"
        case .d30: return "Activity · Last 30 days"
        }
    }

    var dayCount: Int {
        switch self {
        case .today: return 1
        case .d7: return 7
        case .d30: return 30
        }
    }
}

enum EditorialActivityZoneTone: Equatable, Sendable {
    case recovery
    case endurance
    case aerobic
    case threshold
    case peak
}

struct EditorialActivityZoneRow: Identifiable, Equatable, Sendable {
    let id: Int // 1...5
    let label: String
    let minutes: Double
    let percent: Int
    let fraction: Double
    let tone: EditorialActivityZoneTone

    var minutesLabel: String {
        let rounded = Int(minutes.rounded())
        if rounded >= 60 {
            return EditorialMath.formatShortDuration(minutes: Double(rounded))
        }
        return "\(rounded)m"
    }
}

struct EditorialActivitySession: Identifiable, Equatable {
    let id: String
    let row: WorkoutRow
    let sportKey: String
    let title: String
    let dateLabel: String
    let metaLabel: String
    let strainText: String
    let hasStrain: Bool
    let durationText: String
}

struct EditorialActivityDigest: Equatable {
    let window: EditorialActivityWindow
    let heroValue: String
    let heroUnit: String
    let activeTimeText: String
    let verdictLead: String
    let verdictEmphasis: String
    let verdictTail: String
    let verdictIsPositive: Bool
    let sessionsCountText: String
    let stepsText: String
    let stepsSublabel: String
    let activeKcalText: String
    let distanceText: String
    let totalZoneMinutes: Double
    let zoneSegments: [EditorialActivityZoneRow] // Z1 -> Z5 for stacked bar
    let zoneLedger: [EditorialActivityZoneRow]   // Z5 -> Z1 for table rows
    let heatmap: ActivityHeatmap.Grid
    let heatmapAvgKcalText: String?
    let availableSports: [String]
    let sessions: [EditorialActivitySession]
}

enum EditorialActivityBuilder {
    private static let shortDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale.current
        f.dateFormat = "EEE"
        return f
    }()

    private static let monthDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale.current
        f.dateFormat = "MMM d"
        return f
    }()

    static func build(
        window: EditorialActivityWindow,
        sportFilter: String?,
        anchorDayKey: String,
        summaries: [DaySummary],
        workouts: [WorkoutRow],
        dailyKcalByDay: [String: Double],
        stepsProvider: (String) -> EditorialStepCount?,
        distanceSystem: UnitSystem,
        effortFactor: Double,
        strainScaleMax: String,
        strainCeiling: Double?
    ) -> EditorialActivityDigest {
        let dayKeys = windowDayKeys(anchorDayKey: anchorDayKey, count: window.dayCount)
        let dayKeySet = Set(dayKeys)

        let windowWorkouts = workouts
            .filter { dayKeySet.contains(localDayKey(ts: $0.startTs)) }
            .sorted { $0.startTs > $1.startTs }

        let availableSports = Array(
            Set(windowWorkouts.map { WorkoutSource.displaySport($0.sport) })
        ).sorted()

        let filteredWorkouts: [WorkoutRow]
        if let sportFilter {
            filteredWorkouts = windowWorkouts.filter { WorkoutSource.displaySport($0.sport) == sportFilter }
        } else {
            filteredWorkouts = windowWorkouts
        }

        let totalDurationMin = filteredWorkouts.reduce(0.0) { sum, row in
            sum + (row.durationS ?? Double(max(0, row.endTs - row.startTs))) / 60.0
        }
        let activeTimeText = totalDurationMin > 0
            ? EditorialMath.formatShortDuration(minutes: totalDurationMin)
            : "—"

        let windowSummaries = summaries.filter { dayKeySet.contains($0.dayKey) }
        let dayStrains = windowSummaries.compactMap(\.strainDisplay)
        let avgOrDayStrain: Double? = {
            if window == .today {
                if let s = windowSummaries.last?.strainDisplay { return s }
                let workoutStrain = filteredWorkouts.compactMap(\.strain).reduce(0, +)
                return workoutStrain > 0 ? workoutStrain * effortFactor : nil
            }
            return EditorialMath.mean(dayStrains)
        }()

        let heroValue = avgOrDayStrain.map { String(format: "%.1f", $0) } ?? "—"
        let heroUnit = window == .today ? "day strain" : "avg strain"

        let stepsValues = dayKeys.compactMap { stepsProvider($0)?.count }
        let stepsText: String = {
            guard !stepsValues.isEmpty else { return "—" }
            let val = window == .today
                ? stepsValues.reduce(0, +)
                : Int((Double(stepsValues.reduce(0, +)) / Double(stepsValues.count)).rounded())
            return NumberFormatter.localizedString(from: NSNumber(value: val), number: .decimal)
        }()
        let stepsSublabel = window == .today ? "STEPS" : "STEPS/DAY"

        let workoutKcal = filteredWorkouts.compactMap(\.energyKcal).reduce(0, +)
        let dailyKcalSum = dayKeys.compactMap { dailyKcalByDay[$0] }.reduce(0, +)
        let displayKcal = workoutKcal > 0 ? workoutKcal : dailyKcalSum
        let activeKcalText: String = displayKcal > 0
            ? "\(NumberFormatter.localizedString(from: NSNumber(value: Int(displayKcal.rounded())), number: .decimal)) kcal"
            : "—"

        let positiveDistancesM = filteredWorkouts.compactMap(\.distanceM).filter { $0 > 0 }
        let distanceText = positiveDistancesM.isEmpty
            ? "—"
            : UnitFormatter.distanceFromKilometers(positiveDistancesM.reduce(0, +) / 1000.0, system: distanceSystem)

        let verdict = buildVerdict(
            window: window,
            sessionCount: filteredWorkouts.count,
            strain: avgOrDayStrain,
            ceiling: strainCeiling,
            activeMinutes: totalDurationMin,
            strainScaleMax: strainScaleMax
        )

        let (zoneSegments, zoneLedger, totalZoneMinutes) = buildZones(from: filteredWorkouts)

        let heatmap = ActivityHeatmap.build(values: dailyKcalByDay, today: anchorDayKey)
        let positiveDays = heatmap.columns.flatMap { $0 }.compactMap(\.value).filter { $0 > 0 }
        let heatmapAvgKcalText: String? = positiveDays.isEmpty ? nil : {
            let avg = Int((positiveDays.reduce(0, +) / Double(positiveDays.count)).rounded())
            let formatted = NumberFormatter.localizedString(from: NSNumber(value: avg), number: .decimal)
            return "\(formatted) KCAL AVG"
        }()

        let sessions = filteredWorkouts.map { row in
            makeSession(
                row: row,
                anchorDayKey: anchorDayKey,
                distanceSystem: distanceSystem,
                effortFactor: effortFactor
            )
        }

        return EditorialActivityDigest(
            window: window,
            heroValue: heroValue,
            heroUnit: heroUnit,
            activeTimeText: activeTimeText,
            verdictLead: verdict.lead,
            verdictEmphasis: verdict.emphasis,
            verdictTail: verdict.tail,
            verdictIsPositive: verdict.isPositive,
            sessionsCountText: "\(filteredWorkouts.count)",
            stepsText: stepsText,
            stepsSublabel: stepsSublabel,
            activeKcalText: activeKcalText,
            distanceText: distanceText,
            totalZoneMinutes: totalZoneMinutes,
            zoneSegments: zoneSegments,
            zoneLedger: zoneLedger,
            heatmap: heatmap,
            heatmapAvgKcalText: heatmapAvgKcalText,
            availableSports: availableSports,
            sessions: sessions
        )
    }

    private static func buildZones(from rows: [WorkoutRow]) -> (
        segments: [EditorialActivityZoneRow],
        ledger: [EditorialActivityZoneRow],
        total: Double
    ) {
        guard let summary = WorkoutZones.summary(from: rows), summary.totalMinutes > 0 else {
            return ([], [], 0)
        }
        let total = summary.totalMinutes
        let specs: [(Int, String, EditorialActivityZoneTone)] = [
            (1, "Z1 · Recovery", .recovery),
            (2, "Z2 · Endurance", .endurance),
            (3, "Z3 · Aerobic", .aerobic),
            (4, "Z4 · Threshold", .threshold),
            (5, "Z5 · Peak", .peak)
        ]
        let segments = specs.enumerated().map { idx, spec in
            let mins = summary.minutes[idx]
            let frac = mins / total
            return EditorialActivityZoneRow(
                id: spec.0,
                label: spec.1,
                minutes: mins,
                percent: Int((frac * 100).rounded()),
                fraction: frac,
                tone: spec.2
            )
        }
        let ledger = segments.reversed().filter { $0.minutes >= 0.5 }
        return (segments.filter { $0.minutes > 0 }, ledger, total)
    }

    private static func makeSession(
        row: WorkoutRow,
        anchorDayKey: String,
        distanceSystem: UnitSystem,
        effortFactor: Double
    ) -> EditorialActivitySession {
        let sportDisplay = WorkoutSource.displaySport(row.sport)
        let trimmedNotes = row.notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title = (!trimmedNotes.isEmpty && trimmedNotes.count <= 28) ? trimmedNotes : sportDisplay

        let startDate = Date(timeIntervalSince1970: TimeInterval(row.startTs))
        let dayKey = localDayKey(ts: row.startTs)
        let yesterdayKey = EditorialTodayNarrative.shiftDayKey(anchorDayKey, by: -1)
        let timeStr = EditorialSleepFormat.timeFormatter.string(from: startDate)
        let dayPart: String
        if dayKey == anchorDayKey {
            dayPart = "TODAY"
        } else if dayKey == yesterdayKey {
            dayPart = "YESTERDAY"
        } else {
            let daysAgo = dayOffset(from: dayKey, to: anchorDayKey)
            if daysAgo > 0 && daysAgo < 7 {
                dayPart = shortDayFormatter.string(from: startDate).uppercased()
            } else {
                dayPart = monthDayFormatter.string(from: startDate).uppercased()
            }
        }

        var metaParts: [String] = []
        if let dist = row.distanceM, dist > 0 {
            metaParts.append(UnitFormatter.distanceFromMeters(dist, system: distanceSystem))
        }
        if let avgHr = row.avgHr {
            metaParts.append("Avg \(avgHr) bpm")
        } else if let kcal = row.energyKcal, kcal > 0 {
            metaParts.append("\(Int(kcal.rounded())) kcal")
        }
        metaParts.append(sourceDisplay(row))

        let durMin = (row.durationS ?? Double(max(0, row.endTs - row.startTs))) / 60.0
        let durationText = EditorialMath.formatShortDuration(minutes: durMin)
        let strainText = row.strain.map { String(format: "%.1f", $0 * effortFactor) } ?? "—"

        return EditorialActivitySession(
            id: "\(row.startTs)-\(row.sport)-\(row.source)",
            row: row,
            sportKey: sportDisplay,
            title: title,
            dateLabel: "\(dayPart) · \(timeStr)",
            metaLabel: metaParts.joined(separator: " · "),
            strainText: strainText,
            hasStrain: row.strain != nil,
            durationText: durationText
        )
    }

    private static func sourceDisplay(_ row: WorkoutRow) -> String {
        switch WorkoutSource.classify(row.source) {
        case .whoop: return "WHOOP"
        case .apple: return "Apple"
        case .detected: return "Detected"
        case .manual: return "Manual"
        case .lifting: return "Lifting"
        case .activityFile: return "File"
        }
    }

    private static func buildVerdict(
        window: EditorialActivityWindow,
        sessionCount: Int,
        strain: Double?,
        ceiling: Double?,
        activeMinutes: Double,
        strainScaleMax: String
    ) -> (lead: String, emphasis: String, tail: String, isPositive: Bool) {
        if sessionCount == 0 && (strain ?? 0) <= 0.1 {
            return (
                lead: window == .today ? "Rest day so far — " : "Quiet stretch — ",
                emphasis: "no workouts",
                tail: window == .today ? " logged yet today." : " recorded in this window.",
                isPositive: true
            )
        }
        if window == .today, let strain, let ceiling, ceiling > 0 {
            if strain >= ceiling {
                return (
                    lead: "Above ceiling — ",
                    emphasis: "daily load",
                    tail: String(format: " passed your %.1f target.", ceiling),
                    isPositive: false
                )
            }
            if strain / ceiling >= 0.85 {
                return (
                    lead: "Near target — ",
                    emphasis: "cardio load",
                    tail: String(format: " approaches your %.1f ceiling.", ceiling),
                    isPositive: false
                )
            }
            return (
                lead: "On pace — ",
                emphasis: "strain",
                tail: String(format: " sits comfortably under your %.1f ceiling.", ceiling),
                isPositive: true
            )
        }
        if let strain {
            let scale = Double(strainScaleMax) ?? 21.0
            let ratio = scale > 0 ? strain / scale : 0
            if ratio >= 0.72 {
                return (
                    lead: "High-output block — ",
                    emphasis: "training load",
                    tail: " is elevated across this window.",
                    isPositive: false
                )
            }
            return (
                lead: "Steady rhythm — ",
                emphasis: "\(Int(activeMinutes.rounded()))m active",
                tail: " across \(sessionCount) \(sessionCount == 1 ? "session" : "sessions").",
                isPositive: true
            )
        }
        return (
            lead: "Logged — ",
            emphasis: "\(sessionCount) \(sessionCount == 1 ? "session" : "sessions")",
            tail: " recorded in this window.",
            isPositive: true
        )
    }

    private static func windowDayKeys(anchorDayKey: String, count: Int) -> [String] {
        (0..<count).compactMap { offset in
            EditorialTodayNarrative.shiftDayKey(anchorDayKey, by: -offset)
        }
    }

    private static func localDayKey(ts: Int) -> String {
        Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval(ts)))
    }

    private static let utcDayParser: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func dayOffset(from older: String, to newer: String) -> Int {
        guard let d1 = utcDayParser.date(from: older),
              let d2 = utcDayParser.date(from: newer) else { return 0 }
        return Int((d2.timeIntervalSince(d1) / 86_400).rounded())
    }
}
#endif
