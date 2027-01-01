import XCTest
import WhoopStore

final class SleepInclusionSpansTests: XCTestCase {
    func testExcludingAndReincludingAStoredSessionRoundTrips() {
        let excluded = SleepInclusionSpans.settingIncluded(false, startTs: 1000, endTs: 2000, in: [])
        XCTAssertEqual(excluded, ["1000:2000"])

        let included = SleepInclusionSpans.settingIncluded(true, startTs: 1000, endTs: 2000, in: excluded)
        XCTAssertTrue(included.isEmpty)
    }

    func testUpdatingSpanReplacesExistingTokenForStableStartKey() {
        let updated = SleepInclusionSpans.settingIncluded(
            false,
            startTs: 1000,
            endTs: 2200,
            in: ["1000:2000", "3000:4000"]
        )
        XCTAssertEqual(updated, ["3000:4000", "1000:2200"])
    }

    func testStoredSessionMatchesImmutableStartAfterEndChanges() {
        let windows = SleepInclusionSpans.windows(from: ["1000:2000"])
        XCTAssertTrue(SleepInclusionSpans.isExcluded(startTs: 1000, windows: windows))
        XCTAssertFalse(SleepInclusionSpans.isExcluded(startTs: 1001, windows: windows))
    }

    func testNewDetectedCopyIsSuppressedOnlyWhenItOverlapsExcludedSpan() {
        let windows = [(start: 1000, end: 2000)]
        XCTAssertTrue(SleepInclusionSpans.overlapsExcluded(startTs: 1100, endTs: 2100, windows: windows))
        XCTAssertFalse(SleepInclusionSpans.overlapsExcluded(startTs: 2000, endTs: 3000, windows: windows))
        XCTAssertFalse(SleepInclusionSpans.overlapsExcluded(startTs: 0, endTs: 1000, windows: windows))
    }

    func testWindowParsingDropsMalformedTokens() {
        let windows = SleepInclusionSpans.windows(from: ["1000:2000", "bad", "3:3", "4:2"])
        XCTAssertEqual(windows.count, 1)
        XCTAssertEqual(windows[0].start, 1000)
        XCTAssertEqual(windows[0].end, 2000)
    }
}
