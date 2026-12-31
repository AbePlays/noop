# Editorial × Swiss UI (iPhone)

A custom, calm, daylight-first UI layered on top of `ryanbr/noop` without modifying `WhoopProtocol`, `WhoopStore`, `StrandAnalytics`, or `RootTabView`.

## Build & Run on your Xcode machine

```bash
git clone https://github.com/AbePlays/noop.git
cd noop
git checkout editorial-ui
brew install xcodegen   # if not already installed
xcodegen generate
open Strand.xcodeproj
```

1. Select the **`NOOPiOS`** scheme and your **iPhone 15 Pro Max**.
2. Keep your signing team and bundle prefix across `xcodegen generate` runs by creating the gitignored `Config/BundleIdSecrets.xcconfig` (template: `Config/BundleIdSecrets.example.xcconfig`):

   ```bash
   cp Config/BundleIdSecrets.example.xcconfig Config/BundleIdSecrets.xcconfig
   ```

   Then uncomment and fill in both values:

   ```
   BUNDLE_ID_PREFIX = com.yourname
   DEVELOPMENT_TEAM = ABCDE12345
   ```

   Your Team ID is under **Xcode → Settings → Accounts** (or `security find-identity -v -p codesigning` shows it in parentheses after your Apple Development certificate). `Config/BundleId.xcconfig` includes this file automatically, so every target picks up the team; a team chosen only in **Signing & Capabilities** is lost on the next regenerate because `Strand.xcodeproj` is rebuilt from `project.yml`.
3. Re-run `xcodegen generate`, then Build & Run (`⌘R`). `project.yml` automatically includes everything under `StrandiOS/Editorial/`.

> Because this Mac only has Command Line Tools, all new files were syntax-checked with `swiftc -parse` and the pure-Foundation baseline math was unit-tested locally. Any minor iOS SDK tweak needed on the first Xcode compile will be easy to spot in `StrandiOS/Editorial/`.

## Architecture (zero-conflict seam)

All custom UI lives in `StrandiOS/Editorial/`:

| File | Role |
|---|---|
| `EditorialTheme.swift` | Daylight & Night Ink palettes, shared spacing and New York serif / SF Pro / SF Mono type scales |
| `EditorialModels.swift` | 4-entity schema (`DaySummary`, `SignalReading`, `PersonalBaseline`, `TimelineEvent`) + rolling IQR math + `EditorialTab` (Today · Body · Sleep · Log · Archive) |
| `EditorialDataStore.swift` | Adapter over `Repository` (`days`, `sleeps`, `workoutRows`, `journalEntries`) + native `noop-journal` writes + sleep-night loading/selection |
| `EditorialComponents.swift` | Shared page/section headings, date steppers, choice controls, modal chrome, hairlines, sleep stage bar, sparklines, IQR range band bar, top bar |
| `TodayEditorialView.swift` | **Today** — insight-first Daylight Monograph with recovery drivers, movement/steps, sleep context, daily plan, pattern, and check-in |
| `BodyBaselineView.swift` | **Body** — live heart-rate entry plus signals grouped by system, with inline meaning/direction guidance, selectable 7/14/30-day personal ranges, expandable trends, and estimated VO₂ max |
| `EditorialLiveView.swift` | **Live** — Editorial real-time heart-rate readout and recent R–R intervals, with device connection guidance |
| `EditorialSleepModels.swift` | **Sleep** view models, formatting, verdict/vitals derivation, and `EditorialSleepBuilder` over upstream `SleepModel` / `Night` / `Stages` |
| `EditorialSleepDemoData.swift` | Dummy-mode sleep nights (good / short / imported states + 30-day history) |
| `EditorialSleepView.swift` | **Sleep** — single-night page (masthead + stepper, hypnogram / imported-totals box, stage ledger, night vitals, 14-night debt ledger, 30-day trend, empty state) |
| `LogTimelineView.swift` | **Log** — date-steppable Timeline Journal (chronological day log with separate nap entries, tappable sleep rows, quick tags & note composer) |
| `ArchiveIndexView.swift` | **Archive** — focused Recovery / Sleep / HRV / Strain trend, period averages versus the prior period, selected-day jump, and recent days |
| `EditorialRootView.swift` | Shell owning the five native tabs, appearance preference, and consistently styled sheets for check-in, metrics, Devices, Editorial Live, and Settings |

### Sleep tab

The fifth tab reads one night at a time from the same repository snapshot the classic `SleepView` uses. `EditorialSleepBuilder.build(inputs:)` calls upstream `SleepModel.build` for the newest night and the pure `SleepModel` static helpers (`navDays`, `mergeDay`, `debtLedger`, `durationTrendPoints`, `consistencySeries`, `typicalStageMin`, `SleepView.stubDaySession`) for older nights. When naps are recorded, the Sleep tab shows a Main sleep / Nap(s) / Total asleep-time split followed by a full-width Nap details section with each nap's time window and stage-derived asleep duration. Sleep and Log clock labels use a consistent 12-hour format. Nap classification and sleep credit use the same main-night grouping as the sleep-debt ledger.

- **Stepping** — the masthead's hairline `‹ ›` buttons walk every night in `SleepModel.navDays` order; Today's sleep section and Log's sleep rows open the Sleep tab on that day's night.
- **Honest gaps** — imported totals-only nights show the stage bar plus a dashed "Timeline unavailable for this night" box instead of a fabricated hypnogram; stage-less days show "No stage data for this night" and dashes in the ledger. Missing vitals show `—` and "Not in import" / "No reading".
- **Demo mode** — with Dummy Mode on, the newest three nights reproduce the good, short, and imported states; older nights fill the 14-night debt ledger and 30-day trend. Today also shows a representative daily plan and building-pattern insight.

The **only** upstream file modified is `StrandiOS/App/StrandiOSApp.swift` (`@AppStorage("noop.editorialUIEnabled")`).
- Tap **`⋯` → Switch to Classic NOOP UI** to jump back to upstream's UI at any time.
- Tap **`RETURN TO EDITORIAL →`** on the top strip in Classic mode to return.

## Keeping synced with `ryanbr/noop`

`main` is left unmodified as a clean mirror of `upstream/main`:

```bash
git remote add upstream https://github.com/ryanbr/noop.git   # once
git fetch upstream
git checkout main && git merge --ff-only upstream/main && git push origin main
git checkout editorial-ui && git rebase main
git push --force-with-lease origin editorial-ui
```

Because `Packages/*` and `RootTabView.swift` are untouched, protocol, storage, and analytics updates from `ryanbr/noop` pull straight in. The only place you may ever need to update after an upstream change is `EditorialDataStore.swift` if a `Repository` or `DailyMetric` field signature changes.
