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
2. Set your signing team under **Signing & Capabilities** (remember to update `BUNDLE_ID_PREFIX` / App Group if using a personal team).
3. Build & Run (`⌘R`). `project.yml` automatically includes everything under `StrandiOS/Editorial/`.

> Because this Mac only has Command Line Tools, all new files were syntax-checked with `swiftc -parse` and the pure-Foundation baseline math was unit-tested locally. Any minor iOS SDK tweak needed on the first Xcode compile will be easy to spot in `StrandiOS/Editorial/`.

## Architecture (zero-conflict seam)

All custom UI lives in `StrandiOS/Editorial/`:

| File | Role |
|---|---|
| `EditorialTheme.swift` | Daylight & Night Ink palettes, New York serif / SF Pro / SF Mono type scale |
| `EditorialModels.swift` | 4-entity schema (`DaySummary`, `SignalReading`, `PersonalBaseline`, `TimelineEvent`) + rolling IQR math |
| `EditorialDataStore.swift` | Adapter over `Repository` (`days`, `sleeps`, `workoutRows`, `journalEntries`) + native `noop-journal` writes |
| `EditorialComponents.swift` | Hairlines, proportional sleep stage bar, sparklines, IQR range band bar, top bar, 4-tab bar |
| `TodayEditorialView.swift` | **Today** — Daylight Monograph (hero verdict, 2×2 vitals grid, sleep bar) |
| `BodyBaselineView.swift` | **Body** — Range Matrix (14-day personal IQR bands with expandable sparklines) |
| `LogTimelineView.swift` | **Log** — Timeline Journal (chronological day log + quick tags & note composer) |
| `ArchiveIndexView.swift` | **Archive** — Index Sheet (`7D / 14D / 30D` inline sparkline table + recent days list) |
| `EditorialRootView.swift` | Shell owning the 4 tabs, Daylight/Night Ink toggle, and sheets for `DevicesView`, `LiveView`, `SettingsView` |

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
