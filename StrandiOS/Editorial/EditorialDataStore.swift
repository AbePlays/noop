#if os(iOS)
import Foundation
import StrandAnalytics
import WhoopStore

/// Thin adapter that reshapes NOOP's `Repository` caches into the 4-entity Editorial schema
/// (`DaySummary`, `SignalReading`, `PersonalBaseline`, `TimelineEvent`).
///
/// Read-only with respect to physiology tables: `WhoopStore` and `StrandAnalytics` remain
/// untouched so upstream rebases stay conflict-free. Journal notes & quick tags persist
/// directly into NOOP's native `noop-journal` namespace via `Repository`.
@MainActor
final class EditorialDataStore: ObservableObject {
    @Published private(set) var summaries: [DaySummary] = []              // oldest -> newest
    @Published private(set) var selectedDayKey: String = ""
    @Published private(set) var workouts: [WorkoutRow] = []
    @Published private(set) var dailyKcalByDay: [String: Double] = [:]
    @Published private(set) var journalEntries: [JournalEntry] = []
    @Published private(set) var sleepNights: [EditorialSleepNight] = []  // newest -> oldest
    @Published private(set) var selectedSleepNightKey: String? = nil
    @Published private(set) var detectedWorkouts: [EditorialDetectedWorkoutReview] = []
    @Published private(set) var isLoaded = false
    @Published private(set) var isDemoMode = false
    @Published private(set) var vo2Max: EditorialVo2MaxSummary?

    private var rawDays: [DailyMetric] = []                               // oldest -> newest
    private var sleepsByDay: [String: [CachedSleepSession]] = [:]
    private var demoRawSignals: [String: [SignalKey: Double]] = [:]
    private var demoEventsByDay: [String: [TimelineEvent]] = [:]
    private var demoJournalEntries: [JournalEntry] = []                   // demo-only check-in overlay
    private var importedSleepDays: Set<String> = []
    private var demoImportedSleepDays: Set<String> = []
    private var demoDetectedHandled = false
    private var appleStepsByDay: [String: Int] = [:]
    private var estimatedStepsByDay: [String: Int] = [:]

    private static let detectedWorkoutReviewKey = "editorial.detectedWorkoutReview.v1"
    private static let detectedWorkoutReviewMaxAge = 30 * 86_400
    private static let detectedWorkoutReviewMaxCount = 200

    private static let dayParser: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let shortDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale.current
        f.dateFormat = "EEE, MMM d"
        return f
    }()

    private static let upperDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE d MMM"
        return f
    }()

    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale.current
        f.dateFormat = "EEEE"
        return f
    }()

    // MARK: - Loading

    func reload(from repo: Repository, demoMode: Bool = false) async {
        self.isDemoMode = demoMode
        if demoMode {
            let dataset = EditorialDemoData.generate()
            self.summaries = dataset.summaries
            self.demoRawSignals = dataset.rawSignals
            self.demoEventsByDay = dataset.eventsByDay
            self.rawDays = []
            self.workouts = dataset.workouts
            self.dailyKcalByDay = dataset.dailyKcalByDay
            self.journalEntries = []
            self.demoJournalEntries = []
            self.importedSleepDays = []
            self.demoImportedSleepDays = EditorialSleepDemoData.importedDayKeys(summaries: dataset.summaries)
            self.appleStepsByDay = [:]
            self.estimatedStepsByDay = [:]
            self.sleepsByDay = [:]
            let demoNights = EditorialSleepDemoData.generate(summaries: dataset.summaries)
            self.sleepNights = demoNights
            self.selectedSleepNightKey = Self.resolveSleepSelection(existing: selectedSleepNightKey,
                                                                    nights: demoNights)
            if selectedDayKey.isEmpty || !dataset.summaries.contains(where: { $0.dayKey == selectedDayKey }) {
                selectedDayKey = dataset.summaries.last?.dayKey ?? Repository.localDayKey(Date())
            }
            let demoHistory = (0..<12).map { index -> Double in
                44.2 + Double(index) * 0.42
            }
            let current = demoHistory.last ?? 48.8
            let previous = demoHistory.dropLast().last
            vo2Max = EditorialVo2MaxSummary(
                currentValue: current,
                formattedValue: String(format: "%.1f", current),
                deltaText: previous.map { String(format: "%+.1f vs 4 weeks", current - $0) },
                history: demoHistory,
                methodLabel: "Estimated · heart-rate ratio"
            )
            await reloadDetectedWorkouts(from: repo)
            isLoaded = true
            return
        }

        async let appleRowsTask = repo.appleDailyRows()
        async let estimatedStepsTask = repo.exploreSeries(key: "steps_est", source: "my-whoop")
        let today = Repository.localDayKey(Date())
        let fromHeatDate = Calendar.current.date(byAdding: .day, value: -100, to: Date()) ?? Date()
        async let heatMetricsTask = repo.dailyMetrics(
            fromDay: Self.dayParser.string(from: fromHeatDate),
            toDay: today
        )
        let loadedWorkouts = await repo.workoutRows(days: 120)
        let loadedJournal = await repo.journalEntries(days: 120)
        let appleRows = await appleRowsTask
        let estimatedSteps = await estimatedStepsTask
        let heatMetrics = await heatMetricsTask
        let days = repo.days.sorted { $0.day < $1.day }
        let sleeps = repo.sleeps
        let allSessions = await repo.allSleepSessions(includeExcluded: true)
        let excludedSleepStarts = repo.excludedSleepStarts()
        let habitual = await repo.habitualMidsleepSec()
        let motions = await repo.sessionMotions(sessions: allSessions)
        let sleepInputs = SleepModelInputs(
            days: days,
            sleeps: sleeps,
            allSessions: allSessions,
            importedSleep: repo.importedSleep,
            habitualMidsleepSec: habitual,
            motionByStart: motions
        )
        let nights = EditorialSleepBuilder.build(inputs: sleepInputs, excludedSleepStarts: excludedSleepStarts)

        self.rawDays = days
        self.appleStepsByDay = Dictionary(
            appleRows.compactMap { row in
                guard let s = row.steps, s > 0 else { return nil }
                return (row.day, s)
            },
            uniquingKeysWith: max
        )
        self.estimatedStepsByDay = Dictionary(
            estimatedSteps.compactMap { p in
                let rounded = Int(p.value.rounded())
                return rounded > 0 ? (p.day, rounded) : nil
            },
            uniquingKeysWith: { _, latest in latest }
        )
        self.workouts = loadedWorkouts
        self.dailyKcalByDay = Dictionary(
            heatMetrics.compactMap { m in m.activeKcalEst.map { (m.day, $0) } },
            uniquingKeysWith: max
        )
        self.journalEntries = loadedJournal
        self.demoJournalEntries = []
        self.importedSleepDays = Set(repo.importedSleep.keys)
        self.demoImportedSleepDays = []
        self.sleepsByDay = Self.groupSleepsByDay(sleeps)
        self.sleepNights = nights
        self.selectedSleepNightKey = Self.resolveSleepSelection(existing: selectedSleepNightKey, nights: nights)
        self.demoRawSignals = [:]
        self.demoEventsByDay = [:]

        let built = days.indices.map { idx in
            Self.buildDaySummary(
                at: idx,
                days: days,
                sleepsByDay: sleepsByDay
            )
        }
        self.summaries = built

        if selectedDayKey.isEmpty || !built.contains(where: { $0.dayKey == selectedDayKey }) {
            selectedDayKey = built.last?.dayKey ?? Repository.localDayKey(Date())
        }
        await loadVo2Max(from: repo)
        await reloadDetectedWorkouts(from: repo)
        isLoaded = true
    }

    func reloadDetectedWorkouts(from repo: Repository) async {
        if isDemoMode {
            if let candidate = Self.demoDetectedCandidate(handled: demoDetectedHandled) {
                let id = "\(candidate.startSec):\(candidate.endSec)"
                let existing = detectedWorkouts.first { $0.id == id }
                detectedWorkouts = [EditorialDetectedWorkoutReview(
                    candidate: candidate,
                    isIncluded: existing?.isIncluded ?? true
                )]
            } else {
                detectedWorkouts = []
            }
            return
        }
        let cutoff = Int(Date().timeIntervalSince1970) - Self.detectedWorkoutReviewMaxAge
        var merged = Self.loadDetectedWorkoutReview()
            .filter { $0.endSec >= cutoff }
        var known = Set(merged.map(\.id))
        for candidate in await repo.autoDetectCandidates() {
            let item = EditorialDetectedWorkoutReview(candidate: candidate)
            guard known.insert(item.id).inserted else { continue }
            merged.append(item)
        }
        merged.sort { $0.startSec > $1.startSec }
        if merged.count > Self.detectedWorkoutReviewMaxCount {
            merged = Array(merged.prefix(Self.detectedWorkoutReviewMaxCount))
        }
        setDetectedWorkoutReviews(merged)
    }

    func setDetectedWorkoutReviews(_ reviews: [EditorialDetectedWorkoutReview], markDemoHandled: Bool = false) {
        if markDemoHandled && isDemoMode {
            demoDetectedHandled = true
        }
        let ordered = reviews.sorted { $0.startSec > $1.startSec }
        detectedWorkouts = Array(ordered.prefix(Self.detectedWorkoutReviewMaxCount))
        guard !isDemoMode else { return }
        guard let data = try? JSONEncoder().encode(detectedWorkouts) else { return }
        UserDefaults.standard.set(data, forKey: Self.detectedWorkoutReviewKey)
    }

    private static func loadDetectedWorkoutReview() -> [EditorialDetectedWorkoutReview] {
        guard let data = UserDefaults.standard.data(forKey: detectedWorkoutReviewKey),
              let decoded = try? JSONDecoder().decode([EditorialDetectedWorkoutReview].self, from: data) else {
            return []
        }
        return decoded
    }

    private static func demoDetectedCandidate(handled: Bool) -> DetectedWorkout? {
        guard PuffinExperiment.autoDetectWorkoutsEnabled, !handled else { return nil }
        let cal = Calendar.current
        let yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: Date())) ?? Date()
        let start = Int(yesterday.timeIntervalSince1970) + 17 * 3600 + 10 * 60
        let end = start + 68 * 60
        return DetectedWorkout(startSec: start, endSec: end, avgBpm: 146, peakBpm: 174, durationMin: 68)
    }

    private func loadVo2Max(from repo: Repository) async {
        let resolution = await repo.resolvedSeries(
            key: "vo2max_est",
            source: "my-whoop",
            days: 4000,
            fullHistory: true
        )
        let throughSelectedDay = resolution.points
            .filter { $0.day <= selectedDayKey }
            .suffix(12)
        guard let latest = throughSelectedDay.last else {
            vo2Max = nil
            return
        }

        let history = throughSelectedDay.map(\.value)
        let prior = history.count >= 5 ? history[history.count - 5] : nil
        let tag = await repo.scoreProvenanceTag(
            resolvedSource: latest.source,
            day: latest.day,
            metricKey: "vo2max_est"
        )
        let method: String
        switch tag {
        case "nes": method = "Estimated · waist-based NES 2011"
        case "uth": method = "Estimated · heart-rate ratio Uth 2004"
        default: method = "Estimated · fitness model"
        }

        vo2Max = EditorialVo2MaxSummary(
            currentValue: latest.value,
            formattedValue: String(format: "%.1f", latest.value),
            deltaText: prior.map { String(format: "%+.1f vs 4 weeks", latest.value - $0) },
            history: history,
            methodLabel: method
        )
    }

    func selectDay(_ dayKey: String) {
        selectedDayKey = dayKey
    }

    func stepSelectedDay(by offset: Int) {
        guard !summaries.isEmpty else { return }
        guard let idx = summaries.firstIndex(where: { $0.dayKey == selectedDayKey }) else {
            selectedDayKey = summaries.last!.dayKey
            return
        }
        let next = max(0, min(summaries.count - 1, idx + offset))
        selectedDayKey = summaries[next].dayKey
    }

    var canStepBackward: Bool {
        guard let idx = summaries.firstIndex(where: { $0.dayKey == selectedDayKey }) else { return false }
        return idx > 0
    }

    var canStepForward: Bool {
        guard let idx = summaries.firstIndex(where: { $0.dayKey == selectedDayKey }) else { return false }
        return idx < summaries.count - 1
    }

    // MARK: - Sleep night selection (newest -> oldest)

    var currentSleepNight: EditorialSleepNight? {
        if let key = selectedSleepNightKey,
           let match = sleepNights.first(where: { $0.dayKey == key }) {
            return match
        }
        return sleepNights.first
    }

    func sleepDebt(forDayKey dayKey: String) -> EditorialSleepDebtSummary? {
        sleepNights.first { $0.dayKey == dayKey }?.debt
    }

    private var selectedSleepIndex: Int? {
        guard let current = currentSleepNight else { return nil }
        return sleepNights.firstIndex(where: { $0.dayKey == current.dayKey })
    }

    /// True when a newer night exists to the right of the current selection (`›` in the masthead).
    var canStepSleepNewer: Bool {
        (selectedSleepIndex ?? 0) > 0
    }

    /// True when an older night exists to the left of the current selection (`‹` in the masthead).
    var canStepSleepOlder: Bool {
        guard let idx = selectedSleepIndex else { return false }
        return idx < sleepNights.count - 1
    }

    /// Step through nights: -1 = newer, +1 = older.
    func stepSelectedSleepNight(by offset: Int) {
        guard let idx = selectedSleepIndex, !sleepNights.isEmpty else { return }
        let next = max(0, min(sleepNights.count - 1, idx + offset))
        selectedSleepNightKey = sleepNights[next].dayKey
    }

    /// Select the night for `dayKey` (used by Today's sleep section and Log's sleep event).
    /// Falls back to the nearest night at or before the requested day, else the oldest night.
    func selectSleepNight(forDayKey dayKey: String) {
        guard !dayKey.isEmpty, !sleepNights.isEmpty else { return }
        if sleepNights.contains(where: { $0.dayKey == dayKey }) {
            selectedSleepNightKey = dayKey
            return
        }
        if let match = sleepNights.first(where: { $0.dayKey <= dayKey }) {
            selectedSleepNightKey = match.dayKey
        } else {
            selectedSleepNightKey = sleepNights.last?.dayKey
        }
    }

    private static func resolveSleepSelection(existing: String?, nights: [EditorialSleepNight]) -> String? {
        if let existing, nights.contains(where: { $0.dayKey == existing }) {
            return existing
        }
        return nights.first?.dayKey
    }

    var currentSummary: DaySummary? {
        summaries.first(where: { $0.dayKey == selectedDayKey }) ?? summaries.last
    }

    var currentRawDay: DailyMetric? {
        rawDays.first(where: { $0.day == selectedDayKey }) ?? rawDays.last
    }

    var recentSummariesNewestFirst: [DaySummary] {
        Array(summaries.suffix(14).reversed())
    }

    func dailyPlan(forDayKey dayKey: String) -> EditorialDailyPlan? {
        guard let summary = summaries.first(where: { $0.dayKey == dayKey }) else { return nil }
        let debt = sleepDebt(forDayKey: dayKey)
        let night = sleepNights.first(where: { $0.dayKey == dayKey })
        let recovery = summary.recoveryPct.map(Double.init)

        var status = "Steady"
        var headline = "Keep today in balance"
        var emphasis = "Balanced"
        var strainCeiling: String?
        if let recovery {
            if recovery < 55 {
                status = "Protect"
                headline = "Protect your recovery"
                emphasis = "Light"
            } else if recovery < 70 {
                status = "Moderate"
                headline = "Build steadily"
                emphasis = "Moderate"
            } else if recovery >= 85 {
                status = "Ready"
                headline = "Train to the plan"
                emphasis = "Normal"
            }
        }

        if (debt?.isInDebt ?? false) {
            status = "Protect"
            headline = "Protect your recovery"
            emphasis = "Light"
        }

        let sleepTarget = night?.needMin ?? debt?.needMin
        let strainScale = summary.strainScaleMax
        if let recovery, let scale = Double(strainScale) {
            let fraction: Double
            if recovery < 55 { fraction = 0.55 }
            else if recovery < 70 { fraction = 0.65 }
            else if recovery < 85 { fraction = 0.80 }
            else { fraction = 1.0 }
            if debt?.isInDebt == true { strainCeiling = String(format: "%.1f", scale * min(fraction, 0.65)) }
            else { strainCeiling = String(format: "%.1f", scale * fraction) }
        }

        let bedtimeLabel: String? = {
            guard let night, !night.naps.isEmpty || night.onsetTs > 0, let wakeTs = Optional(night.wakeTs),
                  sleepTarget != nil else { return nil }
            let targetWake = Date(timeIntervalSince1970: TimeInterval(wakeTs))
            let bedtime = targetWake.addingTimeInterval(-TimeInterval((sleepTarget ?? 0) * 60))
            return EditorialSleepFormat.timeFormatter.string(from: bedtime)
        }()

        var reasons: [String] = []
        if let debt, debt.isInDebt, debt.needMin > 0 {
            reasons.append("sleep debt is \(debt.headline)")
        }
        if let recovery {
            reasons.append("recovery is \(Int(recovery.rounded()))")
        }
        if let baseline = baselines(window: .d14).first(where: { $0.key == .respRate }),
           let z = Double(baseline.zScoreLabel.filter("0123456789.-".contains)) {
            if z >= 0.5 { reasons.append("respiratory rate is above your recent median") }
        }

        let reason = reasons.isEmpty
            ? "Based on your available sleep and recovery signals"
            : "Based on " + reasons.joined(separator: " and ")
        return EditorialDailyPlan(
            status: status,
            headline: headline,
            emphasis: emphasis,
            sleepTargetMinutes: sleepTarget,
            strainCeiling: strainCeiling,
            bedtimeLabel: bedtimeLabel,
            reason: reason
        )
    }

    func strongestBehaviorInsight() -> EditorialBehaviorInsight? {
        if isDemoMode {
            return EditorialBehaviorInsight(
                behavior: "Late meals",
                outcome: "Sleep",
                deltaText: "−31m",
                sampleText: "12 nights with · 18 nights without",
                timingText: "next morning",
                confidenceText: "Building evidence",
                sentence: "Eating close to bedtime appears associated with shorter sleep the next morning.",
                question: "Did you eat close to bedtime?"
            )
        }

        let entries = journalEntries
        guard !entries.isEmpty, !rawDays.isEmpty else { return nil }

        var behaviors: [String: Set<String>] = [:]
        var controls: [String: Set<String>] = [:]
        for entry in entries {
            if entry.answeredYes {
                behaviors[entry.question, default: []].insert(entry.day)
            } else {
                controls[entry.question, default: []].insert(entry.day)
            }
        }

        let recoveryByDay = Dictionary(
            uniqueKeysWithValues: rawDays.compactMap { day in
                day.recovery.map { (day.day, $0) }
            }
        )
        let ranked = EffectRanker.rank(
            behaviors: behaviors,
            controls: controls,
            outcomeByDay: recoveryByDay,
            outcome: "Charge"
        )
        guard let effect = ranked.first(where: { $0.effect.significant })
                ?? ranked.first(where: { $0.confidence == .building }),
              effect.effect.nWith >= 5 || effect.effect.nWithout >= 5 else { return nil }

        let delta = effect.effect.delta
        let arrow = delta > 0 ? "+" : ""
        let deltaText = "\(arrow)\(Int(delta.rounded()))"
        let confidenceText: String
        switch effect.confidence {
        case .solid: confidenceText = "Solid evidence"
        case .building: confidenceText = "Building evidence"
        case .calibrating: confidenceText = "Small evidence"
        }
        return EditorialBehaviorInsight(
            behavior: effect.behavior,
            outcome: effect.outcome,
            deltaText: "\(deltaText)%",
            sampleText: "\(effect.effect.nWith) with · \(effect.effect.nWithout) without",
            timingText: effect.leadLagText,
            confidenceText: confidenceText,
            sentence: effect.sentence(),
            question: effect.behavior
        )
    }

    /// Journal entries backing the check-in and behavior surfaces (in-memory overlay in demo mode).
    private var journalSourceEntries: [JournalEntry] {
        isDemoMode ? demoJournalEntries : journalEntries
    }

    // MARK: - Rolling personal baselines & trend series

    func baselines(window: EditorialWindow = .d14) -> [PersonalBaseline] {
        if isDemoMode {
            guard let endIdx = summaries.firstIndex(where: { $0.dayKey == selectedDayKey }) else {
                return []
            }
            let slice = Array(summaries[0...endIdx].suffix(window.rawValue))
            let currentKey = summaries[endIdx].dayKey
            let keys: [SignalKey] = [.hrv, .rhr, .sleepDuration, .respRate, .skinTemp]
            return keys.compactMap { key in
                let currentVal = demoRawSignals[currentKey]?[key]
                let history = slice.compactMap { demoRawSignals[$0.dayKey]?[key] }
                return EditorialMath.buildBaseline(key: key, current: currentVal, history: history)
            }
        }

        guard let endIdx = rawDays.firstIndex(where: { $0.day == selectedDayKey }) else {
            return []
        }
        let slice = Array(rawDays[0...endIdx].suffix(window.rawValue))
        let current = rawDays[endIdx]
        let keys: [SignalKey] = [.hrv, .rhr, .sleepDuration, .respRate, .skinTemp]

        return keys.compactMap { key in
            let currentVal = Self.value(for: key, in: current)
            let history = slice.compactMap { Self.value(for: key, in: $0) }
            // Keep skinTemp histories on a single scale (deviation vs absolute).
            let filteredHistory: [Double]
            if key == .skinTemp, let c = currentVal {
                let wantAbs = VitalBands.isAbsoluteSkinTemp(c)
                filteredHistory = history.filter { VitalBands.isAbsoluteSkinTemp($0) == wantAbs }
            } else {
                filteredHistory = history
            }
            return EditorialMath.buildBaseline(key: key, current: currentVal, history: filteredHistory)
        }
    }

    func series(for key: SignalKey, window: EditorialWindow) -> [Double] {
        if isDemoMode {
            guard !summaries.isEmpty else { return [] }
            let endIdx = summaries.firstIndex(where: { $0.dayKey == selectedDayKey }) ?? (summaries.count - 1)
            let slice = Array(summaries[0...endIdx].suffix(window.rawValue))
            return slice.compactMap { demoRawSignals[$0.dayKey]?[key] }
        }

        guard !rawDays.isEmpty else { return [] }
        let endIdx = rawDays.firstIndex(where: { $0.day == selectedDayKey }) ?? (rawDays.count - 1)
        let slice = Array(rawDays[0...endIdx].suffix(window.rawValue))
        let values = slice.compactMap { Self.value(for: key, in: $0) }
        if key == .skinTemp, let last = values.last {
            let wantAbs = VitalBands.isAbsoluteSkinTemp(last)
            return values.filter { VitalBands.isAbsoluteSkinTemp($0) == wantAbs }
        }
        return values
    }

    // MARK: - Today v3 digest helpers

    private var todayKey: String { Repository.localDayKey(Date()) }

    /// Recovery % for the last `days` days ending on the selected day (oldest -> newest).
    func recoverySeries(days: Int = 7) -> [Double] {
        guard !summaries.isEmpty else { return [] }
        let endIdx = summaries.firstIndex(where: { $0.dayKey == selectedDayKey }) ?? (summaries.count - 1)
        let slice = Array(summaries[0...endIdx].suffix(max(1, days)))
        return slice.compactMap { $0.recoveryPct.map(Double.init) }
    }

    private func sleepNight(forDayKey dayKey: String) -> EditorialSleepNight? {
        sleepNights.first(where: { $0.dayKey == dayKey })
    }

    /// Sleep need in minutes for the selected night (falls back to the debt ledger's base need).
    private func sleepNeedMinutes(forDayKey dayKey: String) -> Double? {
        if let need = sleepNight(forDayKey: dayKey)?.needMin, need > 0 { return need }
        if let need = sleepDebt(forDayKey: dayKey)?.needMin, need > 0 { return need }
        return nil
    }

    /// Sleep comparison line vs the prior 14-night median (min 4 nights) and sleep need.
    func sleepComparison(forDayKey dayKey: String) -> String? {
        let asleep = summaries.first(where: { $0.dayKey == dayKey })?.sleep?.totalMinutes
            ?? sleepNight(forDayKey: dayKey)?.asleepMin
        let prior = sleepNights
            .filter { $0.dayKey < dayKey && $0.asleepMin > 0 }
            .sorted { $0.dayKey > $1.dayKey }
            .prefix(14)
            .map(\.asleepMin)
        let median = prior.count >= 4 ? EditorialMath.median(Array(prior)) : nil
        return EditorialTodayNarrative.sleepComparison(
            asleepMinutes: asleep,
            medianMinutes: median,
            needMinutes: sleepNeedMinutes(forDayKey: dayKey)
        )
    }

    /// "+ 25m nap" when the day's sleep night has nap asleep time.
    func napText(forDayKey dayKey: String) -> String? {
        EditorialTodayNarrative.napText(minutes: sleepNight(forDayKey: dayKey)?.napMin)
    }

    /// Provenance chip for the night: imported figures first, then HR-only staging.
    func sleepProvenance(forDayKey dayKey: String) -> EditorialSleepProvenance? {
        if isDemoMode {
            return demoImportedSleepDays.contains(dayKey) ? .imported : nil
        }
        if importedSleepDays.contains(dayKey) { return .imported }
        if rawDays.first(where: { $0.day == dayKey })?.sleepHrOnly == true { return .hrOnly }
        return nil
    }

    /// Answers already recorded for the check-in questions on `dayKey`.
    func checkInAnswers(forDayKey dayKey: String) -> [String: Bool] {
        let entries = journalSourceEntries
        var answers: [String: Bool] = [:]
        for question in EditorialCheckInCatalog.questions {
            if let hit = entries.first(where: { $0.day == dayKey && $0.question == question.question }) {
                answers[question.question] = hit.answeredYes
            }
        }
        return answers
    }

    func checkInDigest(forDayKey dayKey: String) -> EditorialCheckInDigest {
        EditorialCheckInDigest(
            dayKey: dayKey,
            questions: EditorialCheckInCatalog.questions,
            answers: checkInAnswers(forDayKey: dayKey)
        )
    }

    /// Calibrating state for the Building pattern card: ticks equal the closest behavior's
    /// smaller paired sample across lags 0...2 against EffectRanker's 5-day gate.
    func patternCalibration() -> EditorialPatternCalibration {
        if isDemoMode {
            let completed = demoJournalEntries.isEmpty ? 0 : 2
            return EditorialTodayNarrative.patternCalibration(
                closestQuestion: "Did you eat close to bedtime?",
                completed: completed,
                hasHistory: !demoJournalEntries.isEmpty
            )
        }
        let entries = journalEntries
        guard !entries.isEmpty, !rawDays.isEmpty else {
            return EditorialTodayNarrative.patternCalibration(closestQuestion: nil, completed: 0, hasHistory: false)
        }

        var behaviors: [String: Set<String>] = [:]
        var controls: [String: Set<String>] = [:]
        for entry in entries {
            if entry.answeredYes {
                behaviors[entry.question, default: []].insert(entry.day)
            } else {
                controls[entry.question, default: []].insert(entry.day)
            }
        }
        let recoveryByDay = Dictionary(
            uniqueKeysWithValues: rawDays.compactMap { day in day.recovery.map { (day.day, $0) } }
        )

        var bestQuestion: String?
        var bestPairs = 0
        var bestAnswers = 0
        for question in behaviors.keys.sorted() {
            let with = behaviors[question] ?? []
            let without = controls[question] ?? []
            var pairs = 0
            for lag in 0...2 {
                let shifted = Self.shiftedOutcome(recoveryByDay, byLag: lag)
                if let effect = BehaviorInsights.effect(
                    behaviorDays: with,
                    controlDays: without,
                    outcomeByDay: shifted,
                    behavior: question,
                    outcome: "Charge"
                ) {
                    pairs = max(pairs, min(effect.nWith, effect.nWithout))
                }
            }
            let answers = with.count + without.count
            let better: Bool
            if pairs != bestPairs {
                better = pairs > bestPairs
            } else if answers != bestAnswers {
                better = answers > bestAnswers
            } else if let current = bestQuestion {
                let order = Self.catalogOrder(question)
                let currentOrder = Self.catalogOrder(current)
                better = order < currentOrder || (order == currentOrder && question < current)
            } else {
                better = true
            }
            if better {
                bestQuestion = question
                bestPairs = pairs
                bestAnswers = answers
            }
        }

        let completed = min(EditorialPatternCalibration.targetCheckIns, bestPairs)
        return EditorialTodayNarrative.patternCalibration(
            closestQuestion: bestQuestion,
            completed: completed,
            hasHistory: true
        )
    }

    private static func catalogOrder(_ question: String) -> Int {
        EditorialCheckInCatalog.questions.firstIndex(where: { $0.question == question }) ?? Int.max
    }

    private static func shiftedOutcome(_ outcomeByDay: [String: Double], byLag lag: Int) -> [String: Double] {
        if lag == 0 { return outcomeByDay }
        var out: [String: Double] = [:]
        out.reserveCapacity(outcomeByDay.count)
        for (day, value) in outcomeByDay {
            if let behaviorKey = EditorialTodayNarrative.shiftDayKey(day, by: -lag) {
                out[behaviorKey] = value
            }
        }
        return out
    }

    /// The footer's single activity line: latest workout, else steps, else notes, else nothing.
    func todaySoFar(forDayKey dayKey: String) -> EditorialTodayActivity {
        let isToday = dayKey == todayKey
        if isDemoMode {
            let events = demoEventsByDay[dayKey] ?? []
            let baseJournalCount = events.filter { $0.kind == .journal }.count
            let checkInCount = demoJournalEntries.filter { $0.day == dayKey && $0.answeredYes }.count
            let noteCount = baseJournalCount + checkInCount
            if let workout = events.filter({ $0.kind == .workout }).max(by: { $0.sortTimestamp < $1.sortTimestamp }) {
                return EditorialTodayActivity(
                    text: Self.demoWorkoutActivity(workout),
                    noteCount: noteCount,
                    isMuted: false
                )
            }
            if noteCount > 0 {
                return EditorialTodayNarrative.notesOnlyActivity(count: noteCount)
            }
            return EditorialTodayNarrative.nothingActivity(isToday: isToday)
        }

        let noteCount = journalEntries.filter { $0.day == dayKey && $0.answeredYes }.count
        let dayWorkouts = workouts.filter { row in
            Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval(row.startTs))) == dayKey
        }
        if let workout = dayWorkouts.max(by: { $0.startTs < $1.startTs }) {
            let trimmedNotes = workout.notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let name = (!trimmedNotes.isEmpty && trimmedNotes.count <= 28) ? trimmedNotes : workout.sport.capitalized
            let durationMin = (workout.durationS ?? Double(max(0, workout.endTs - workout.startTs))) / 60.0
            let strain = workout.strain.map { $0 * UnitPrefs.currentEffortDisplayFactor() }
            return EditorialTodayActivity(
                text: EditorialTodayNarrative.workoutActivity(name: name, durationMinutes: durationMin, strain: strain),
                noteCount: noteCount,
                isMuted: false
            )
        }
        if noteCount > 0 {
            return EditorialTodayNarrative.notesOnlyActivity(count: noteCount)
        }
        return EditorialTodayNarrative.nothingActivity(isToday: isToday)
    }

    private static func demoWorkoutActivity(_ event: TimelineEvent) -> String {
        var parts: [String] = ["Workout"]
        parts.append(contentsOf: event.title.components(separatedBy: " · ").filter { !$0.isEmpty })
        if let detail = event.detail {
            for token in detail.components(separatedBy: " · ") {
                let trimmed = token.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasSuffix("strain"),
                      let rawValue = trimmed.split(separator: " ").first.map(String.init) else { continue }
                let value = rawValue.hasPrefix("+") ? String(rawValue.dropFirst()) : rawValue
                if !value.isEmpty { parts.append("strain \(value)") }
            }
        }
        return parts.joined(separator: " · ")
    }

    /// One bundle of derived Today v3 values for the selected day.
    func todayDigest(forDayKey dayKey: String, behaviorInsight: EditorialBehaviorInsight?) -> EditorialTodayDigest {
        let isToday = dayKey == todayKey
        let summary = summaries.first(where: { $0.dayKey == dayKey })
        let plan = dailyPlan(forDayKey: dayKey)
        let moved = EditorialTodayNarrative.movedSummary(from: baselines(window: .d14))
        let sleepMinutes = summary?.sleep?.totalMinutes ?? sleepNight(forDayKey: dayKey)?.asleepMin
        let why = EditorialTodayNarrative.recoveryWhy(
            score: summary?.recoveryPct,
            moved: moved,
            sleepMinutes: sleepMinutes,
            sleepNeedMinutes: sleepNeedMinutes(forDayKey: dayKey)
        )
        return EditorialTodayDigest(
            dayKey: dayKey,
            isToday: isToday,
            recoverySeries: recoverySeries(days: 7),
            moved: moved,
            why: why,
            sleepComparison: sleepComparison(forDayKey: dayKey),
            napText: napText(forDayKey: dayKey),
            sleepProvenance: sleepProvenance(forDayKey: dayKey),
            strain: EditorialTodayNarrative.strainProgress(
                strain: summary?.strainDisplay,
                ceilingText: plan?.strainCeiling
            ),
            checkIn: isToday ? checkInDigest(forDayKey: dayKey) : nil,
            calibration: behaviorInsight == nil ? patternCalibration() : nil,
            steps: steps(forDayKey: dayKey),
            activity: todaySoFar(forDayKey: dayKey)
        )
    }

    private func steps(forDayKey dayKey: String) -> EditorialStepCount? {
        if isDemoMode {
            guard let index = summaries.firstIndex(where: { $0.dayKey == dayKey }) else { return nil }
            return EditorialStepCount(count: 5_200 + (index * 1_137 % 7_600), isEstimated: false)
        }
        if let count = rawDays.first(where: { $0.day == dayKey })?.steps, count > 0 {
            return EditorialStepCount(count: count, isEstimated: false)
        }
        if let count = appleStepsByDay[dayKey], count > 0 {
            return EditorialStepCount(count: count, isEstimated: false)
        }
        if let count = estimatedStepsByDay[dayKey], count > 0 {
            return EditorialStepCount(count: count, isEstimated: true)
        }
        return nil
    }

    /// Activity tab digest over the requested window and optional sport filter.
    func activityDigest(
        window: EditorialActivityWindow,
        sportFilter: String?,
        distanceSystem: UnitSystem
    ) -> EditorialActivityDigest {
        let anchorDayKey = isDemoMode ? (summaries.last?.dayKey ?? todayKey) : todayKey
        let effortFactor = UnitPrefs.currentEffortDisplayFactor()
        let scaleMax = effortFactor < 0.5 ? "21" : "100"
        let ceiling = dailyPlan(forDayKey: anchorDayKey)?
            .strainCeiling
            .flatMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }

        return EditorialActivityBuilder.build(
            window: window,
            sportFilter: sportFilter,
            anchorDayKey: anchorDayKey,
            summaries: summaries,
            workouts: workouts,
            dailyKcalByDay: dailyKcalByDay,
            stepsProvider: { [self] dayKey in steps(forDayKey: dayKey) },
            distanceSystem: distanceSystem,
            effortFactor: effortFactor,
            strainScaleMax: scaleMax,
            strainCeiling: ceiling
        )
    }

    // MARK: - Chronological day timeline

    func timelineEvents(for dayKey: String) -> [TimelineEvent] {
        if isDemoMode {
            var events = demoEventsByDay[dayKey] ?? []
            events.append(contentsOf: demoJournalEvents(for: dayKey))
            events.append(contentsOf: napEvents(for: dayKey))
            return events.sorted { $0.sortTimestamp < $1.sortTimestamp }
        }

        var events: [TimelineEvent] = []
        let dayStartTs = Self.startOfDayTs(dayKey) ?? Int(Date().timeIntervalSince1970)

        // 1. Primary sleep session for this day.
        if let summary = summaries.first(where: { $0.dayKey == dayKey }),
           let sleep = summary.sleep {
            let primarySession = sleepsByDay[dayKey]?.max(by: { ($0.endTs - $0.effectiveStartTs) < ($1.endTs - $1.effectiveStartTs) })
            let sortTs = primarySession?.effectiveStartTs ?? (dayStartTs - 3600)
            var chips: [(String, String)] = [
                ("Deep", sleep.deepLabel),
                ("REM", sleep.remLabel)
            ]
            if let eff = sleep.efficiencyPct {
                chips.append(("Eff", "\(eff)%"))
            }
            events.append(TimelineEvent(
                id: "sleep-\(dayKey)",
                sortTimestamp: sortTs,
                timeLabel: sleep.onsetTimeLabel ?? "Sleep",
                kind: .sleep,
                title: "Sleep · \(sleep.totalLabel)",
                detail: sleep.summaryRangeLabel,
                chips: chips,
                sleepBar: sleep,
                deletableQuestion: nil
            ))

            // 2. Morning baseline immediately following wake.
            let wakeTs = primarySession?.endTs ?? (dayStartTs + 7 * 3600)
            var bChips: [(String, String)] = []
            if let hrv = summary.signals[.hrv] {
                bChips.append(("HRV", "\(Int(hrv.value.rounded()))ms"))
            }
            if let rhr = summary.signals[.rhr] {
                bChips.append(("RHR", "\(Int(rhr.value.rounded()))"))
            }
            if let resp = summary.signals[.respRate] {
                bChips.append(("Resp", String(format: "%.1f", resp.value)))
            }
            if !bChips.isEmpty {
                events.append(TimelineEvent(
                    id: "baseline-\(dayKey)",
                    sortTimestamp: wakeTs + 60,
                    timeLabel: sleep.wakeTimeLabel ?? "07:00",
                    kind: .baseline,
                    title: "Morning Baseline",
                    detail: summary.brief,
                    chips: bChips,
                    sleepBar: nil,
                    deletableQuestion: nil
                ))
            }
        }

        // 3. Workouts falling on this local calendar day.
        let dayWorkouts = workouts.filter { row in
            Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval(row.startTs))) == dayKey
        }
        let effortFactor = UnitPrefs.currentEffortDisplayFactor()
        for w in dayWorkouts {
            let startDate = Date(timeIntervalSince1970: TimeInterval(w.startTs))
            let durMin = (w.durationS ?? Double(max(0, w.endTs - w.startTs))) / 60.0
            let title = "\(w.sport.capitalized) · \(EditorialMath.formatDuration(minutes: durMin))"
            var parts: [String] = []
            if let avg = w.avgHr { parts.append("Avg HR \(avg) bpm") }
            if let max = w.maxHr { parts.append("peak \(max)") }
            if let s = w.strain { parts.append(String(format: "+%.1f strain", s * effortFactor)) }
            if let notes = w.notes, !notes.isEmpty { parts.append(notes) }

            events.append(TimelineEvent(
                id: "workout-\(w.startTs)-\(w.sport)",
                sortTimestamp: w.startTs,
                timeLabel: EditorialSleepFormat.timeFormatter.string(from: startDate),
                kind: .workout,
                title: title,
                detail: parts.isEmpty ? nil : parts.joined(separator: " · "),
                chips: [],
                sleepBar: nil,
                deletableQuestion: nil
            ))
        }

        // 4. Native & imported journal answers / notes for this day.
        let dayJournal = journalEntries.filter { $0.day == dayKey && $0.answeredYes }
        for (idx, entry) in dayJournal.enumerated() {
            let sortTs = dayStartTs + 20 * 3600 + idx
            let noteText: String?
            if let n = entry.notes, !n.isEmpty {
                noteText = n
            } else if let num = entry.numericValue {
                noteText = String(format: "%.1f logged", num)
            } else {
                noteText = "Logged to NOOP journal"
            }

            events.append(TimelineEvent(
                id: "journal-\(dayKey)-\(entry.question)",
                sortTimestamp: sortTs,
                timeLabel: "Log",
                kind: .journal,
                title: entry.question,
                detail: noteText,
                chips: [],
                sleepBar: nil,
                deletableQuestion: entry.question
            ))
        }

        events.append(contentsOf: napEvents(for: dayKey))
        return events.sorted { $0.sortTimestamp < $1.sortTimestamp }
    }

    /// Timeline rows for check-in answers recorded in demo mode's in-memory journal overlay.
    private func demoJournalEvents(for dayKey: String) -> [TimelineEvent] {
        let entries = demoJournalEntries.filter { $0.day == dayKey && $0.answeredYes }
        guard !entries.isEmpty else { return [] }
        let dayStartTs = Self.startOfDayTs(dayKey) ?? Int(Date().timeIntervalSince1970)
        return entries.enumerated().map { idx, entry in
            let noteText: String
            if let notes = entry.notes, !notes.isEmpty {
                noteText = notes
            } else {
                noteText = "Logged to NOOP journal"
            }
            return TimelineEvent(
                id: "journal-\(dayKey)-\(entry.question)",
                sortTimestamp: dayStartTs + 20 * 3600 + idx,
                timeLabel: "Log",
                kind: .journal,
                title: entry.question,
                detail: noteText,
                chips: [],
                sleepBar: nil,
                deletableQuestion: entry.question
            )
        }
    }

    private func napEvents(for dayKey: String) -> [TimelineEvent] {
        guard let night = sleepNights.first(where: { $0.dayKey == dayKey }) else { return [] }
        return night.naps.map { nap in
            let title = nap.asleepMin.map {
                String(localized: "Nap · \(EditorialMath.formatDuration(minutes: $0)) asleep")
            } ?? String(localized: "Nap")
            let date = Date(timeIntervalSince1970: TimeInterval(nap.startTs))
            return TimelineEvent(
                id: "nap-\(dayKey)-\(nap.id)",
                sortTimestamp: nap.startTs,
                timeLabel: EditorialSleepFormat.timeFormatter.string(from: date),
                kind: .nap,
                title: title,
                detail: nap.windowLabel,
                chips: [],
                sleepBar: nil,
                deletableQuestion: nil
            )
        }
    }

    // MARK: - Journal mutations (native noop-journal namespace)

    func addJournalNote(_ text: String, detail: String? = nil, repo: Repository) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let targetDay = selectedDayKey.isEmpty ? Repository.localDayKey(Date()) : selectedDayKey
        if isDemoMode {
            let now = Date()
            let event = TimelineEvent(
                id: "demo-note-\(UUID().uuidString)",
                sortTimestamp: Int(now.timeIntervalSince1970),
                timeLabel: EditorialSleepFormat.timeFormatter.string(from: now),
                kind: .journal,
                title: trimmed,
                detail: detail ?? "Demo note (in-memory only)",
                chips: [],
                sleepBar: nil,
                deletableQuestion: trimmed
            )
            demoEventsByDay[targetDay, default: []].append(event)
            return
        }
        await repo.saveJournalAnswer(
            day: targetDay,
            question: trimmed,
            answeredYes: true,
            notes: detail
        )
        journalEntries = await repo.journalEntries(days: 120)
    }

    func removeJournalEntry(question: String, dayKey: String, repo: Repository) async {
        if isDemoMode {
            demoEventsByDay[dayKey]?.removeAll { $0.deletableQuestion == question }
            demoJournalEntries.removeAll { $0.day == dayKey && $0.question == question }
            return
        }
        await repo.clearJournalAnswer(day: dayKey, question: question)
        journalEntries = await repo.journalEntries(days: 120)
    }

    /// Saves one Yes/No answer from the morning check-in sheet (demo keeps it in an in-memory overlay).
    func saveCheckInAnswer(question: String, answer: Bool, dayKey: String, repo: Repository) async {
        if isDemoMode {
            demoJournalEntries.removeAll { $0.day == dayKey && $0.question == question }
            demoJournalEntries.append(JournalEntry(day: dayKey, question: question, answeredYes: answer, notes: nil))
            return
        }
        await repo.saveJournalAnswer(day: dayKey, question: question, answeredYes: answer, notes: nil)
        journalEntries = await repo.journalEntries(days: 120)
    }

    /// Clears one check-in answer (tri-state: tapping the selected answer again).
    func clearCheckInAnswer(question: String, dayKey: String, repo: Repository) async {
        if isDemoMode {
            demoJournalEntries.removeAll { $0.day == dayKey && $0.question == question }
            return
        }
        await repo.clearJournalAnswer(day: dayKey, question: question)
        journalEntries = await repo.journalEntries(days: 120)
    }

    // MARK: - Pure builders

    private static func value(for key: SignalKey, in day: DailyMetric) -> Double? {
        switch key {
        case .hrv: return day.avgHrv
        case .rhr: return day.restingHr.map(Double.init)
        case .sleepDuration: return day.totalSleepMin.map { $0 / 60.0 }
        case .respRate: return day.respRateBpm
        case .skinTemp: return day.skinTempDevC
        case .strain:
            guard let raw = day.strain else { return nil }
            return raw * UnitPrefs.currentEffortDisplayFactor()
        }
    }

    private static func buildDaySummary(
        at index: Int,
        days: [DailyMetric],
        sleepsByDay: [String: [CachedSleepSession]]
    ) -> DaySummary {
        let d = days[index]
        let prior14 = index > 0 ? Array(days[0..<index].suffix(14)) : []
        let prior7 = index > 0 ? Array(days[0..<index].suffix(7)) : []

        let date = dayParser.date(from: d.day) ?? Date()
        let dayOfYear = Calendar.current.ordinality(of: .day, in: .year, for: date)

        let recoveryPct = d.recovery.map { Int($0.rounded()) }
        let recAvg7 = EditorialMath.mean(prior7.compactMap(\.recovery))
        let recDelta7d: Int? = {
            guard let rec = recoveryPct, let avg = recAvg7 else { return nil }
            return rec - Int(avg.rounded())
        }()

        let hrvAvg = EditorialMath.mean(prior14.compactMap(\.avgHrv))
        let hrvDelta = (d.avgHrv != nil && hrvAvg != nil) ? (d.avgHrv! - hrvAvg!) : nil

        let rhrAvg = EditorialMath.mean(prior14.compactMap { $0.restingHr.map(Double.init) })
        let rhrDelta = (d.restingHr != nil && rhrAvg != nil) ? (Double(d.restingHr!) - rhrAvg!) : nil

        let respAvg = EditorialMath.mean(prior14.compactMap(\.respRateBpm))
        let respDelta = (d.respRateBpm != nil && respAvg != nil) ? (d.respRateBpm! - respAvg!) : nil
        let factor = UnitPrefs.currentEffortDisplayFactor()
        let scaleMax = factor < 0.5 ? "21" : "100"
        let strainDisplay = d.strain.map { $0 * factor }

        var signals: [SignalKey: SignalReading] = [:]
        if let hrv = d.avgHrv {
            signals[.hrv] = SignalReading(
                key: .hrv,
                value: hrv,
                formattedValue: "\(Int(hrv.rounded()))",
                deltaText: hrvDelta.map { EditorialMath.formatSignedDelta($0, unit: "vs avg") },
                isFavorable: hrvDelta.map { abs($0) < 1 ? true : $0 > 0 }
            )
        }
        if let rhr = d.restingHr {
            signals[.rhr] = SignalReading(
                key: .rhr,
                value: Double(rhr),
                formattedValue: "\(rhr)",
                deltaText: rhrDelta.map { EditorialMath.formatSignedDelta($0, unit: "vs avg") },
                isFavorable: rhrDelta.map { abs($0) < 0.8 ? true : $0 < 0 }
            )
        }
        if let resp = d.respRateBpm {
            signals[.respRate] = SignalReading(
                key: .respRate,
                value: resp,
                formattedValue: String(format: "%.1f", resp),
                deltaText: respDelta.map { EditorialMath.formatSignedDelta($0, unit: "", decimals: 1) } ?? "Baseline",
                isFavorable: nil
            )
        }
        if let temp = d.skinTempDevC {
            signals[.skinTemp] = SignalReading(
                key: .skinTemp,
                value: temp,
                formattedValue: String(format: "%+.1f", temp),
                deltaText: "vs baseline",
                isFavorable: nil
            )
        }
        if let strain = strainDisplay {
            signals[.strain] = SignalReading(
                key: .strain,
                value: strain,
                formattedValue: String(format: "%.1f", strain),
                deltaText: "of \(scaleMax)",
                isFavorable: nil
            )
        }
        if let sleepMin = d.totalSleepMin {
            signals[.sleepDuration] = SignalReading(
                key: .sleepDuration,
                value: sleepMin / 60.0,
                formattedValue: EditorialMath.formatDuration(minutes: sleepMin),
                deltaText: d.efficiency.map { "\(Int(($0 * 100).rounded()))% eff" },
                isFavorable: nil
            )
        }

        let sleep = buildSleepBreakdown(day: d, sessions: sleepsByDay[d.day] ?? [])
        let copy = EditorialMath.verdict(
            recoveryPct: recoveryPct,
            hrvDelta: hrvDelta,
            sleepMinutes: d.totalSleepMin
        )

        return DaySummary(
            dayKey: d.day,
            indexNumber: dayOfYear,
            shortDateLabel: shortDateFormatter.string(from: date),
            upperDateLabel: upperDateFormatter.string(from: date).uppercased(),
            weekdayLabel: weekdayFormatter.string(from: date),
            recoveryPct: recoveryPct,
            recoveryDelta7d: recDelta7d,
            verdictLead: copy.lead,
            verdictEmphasis: copy.emphasis,
            brief: copy.brief,
            strainDisplay: strainDisplay,
            strainScaleMax: scaleMax,
            sleep: sleep,
            signals: signals
        )
    }

    private static func buildSleepBreakdown(
        day: DailyMetric,
        sessions: [CachedSleepSession]
    ) -> SleepBreakdown? {
        guard let total = day.totalSleepMin, total > 0 else { return nil }
        let deep = day.deepMin ?? 0
        let light = day.lightMin ?? 0
        let rem = day.remMin ?? 0
        let effPct = day.efficiency.map { Int(($0 * 100).rounded()) }

        // Prefer the longest sleep block on this day for onset/wake timestamps and hypnogram slices.
        let primary = sessions.max { ($0.endTs - $0.effectiveStartTs) < ($1.endTs - $1.effectiveStartTs) }
        let wakeFromSession: Double? = primary.map {
            let spanMin = Double(max(0, $0.endTs - $0.effectiveStartTs)) / 60.0
            return max(0, spanMin - total)
        }
        let wake = wakeFromSession ?? max(0, (effPct.map { total * (100 - Double($0)) / max(1, Double($0)) }) ?? 0)

        let onsetLabel = primary.map {
            EditorialSleepFormat.timeFormatter.string(from: Date(timeIntervalSince1970: TimeInterval($0.effectiveStartTs)))
        }
        let wakeLabel = primary.map {
            EditorialSleepFormat.timeFormatter.string(from: Date(timeIntervalSince1970: TimeInterval($0.endTs)))
        }

        // Build clean summary slices: real decoded hypnogram segments when dense & sane, else proportional block summary.
        let decoded = AnalyticsEngine.decodeStages(primary?.stagesJSON)
        let slices: [StageSlice]
        if !decoded.isEmpty {
            let totalSpan = Double(max(1, decoded.reduce(0) { $0 + max(0, $1.end - $1.start) }))
            slices = decoded.enumerated().compactMap { idx, seg in
                let dur = Double(max(0, seg.end - seg.start))
                guard dur > 0 else { return nil }
                let stage: StageSlice.Stage
                switch seg.stage {
                case "deep": stage = .deep
                case "rem": stage = .rem
                case "wake": stage = .wake
                default: stage = .light
                }
                return StageSlice(id: idx, stage: stage, fraction: dur / totalSpan)
            }
        } else {
            let sum = max(1, deep + light + rem + wake)
            slices = [
                StageSlice(id: 0, stage: .wake, fraction: (wake * 0.55) / sum),
                StageSlice(id: 1, stage: .deep, fraction: deep / sum),
                StageSlice(id: 2, stage: .light, fraction: light / sum),
                StageSlice(id: 3, stage: .rem, fraction: rem / sum),
                StageSlice(id: 4, stage: .wake, fraction: (wake * 0.45) / sum)
            ].filter { $0.fraction > 0.005 }
        }

        return SleepBreakdown(
            totalMinutes: total,
            efficiencyPct: effPct,
            deepMinutes: deep,
            lightMinutes: light,
            remMinutes: rem,
            wakeMinutes: wake,
            onsetTimeLabel: onsetLabel,
            wakeTimeLabel: wakeLabel,
            timelineSlices: slices
        )
    }

    private static func groupSleepsByDay(_ sessions: [CachedSleepSession]) -> [String: [CachedSleepSession]] {
        Dictionary(grouping: sessions) { session in
            Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval(session.endTs)))
        }
    }

    private static func startOfDayTs(_ dayKey: String) -> Int? {
        dayParser.date(from: dayKey).map { Int($0.timeIntervalSince1970) }
    }
}
#endif
