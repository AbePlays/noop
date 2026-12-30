import XCTest
@testable import StrandAnalytics
import WhoopProtocol

/// HR-gated onset trim: a still-awake lead-in (lying in bed watching a film) must not become
/// bedtime, while a flat/elevated-HR night with no dip to anchor to must be left alone.
/// Mirrors `SleepOnsetTrimTest.kt`.
final class SleepOnsetTrimTests: XCTestCase {

    // 2026-06-10 00:00:00 UTC.
    private let refMidnight = 1_749_513_600

    private func stillGravity(start: Int, durationS: Int) -> [GravitySample] {
        (0..<durationS).map { GravitySample(ts: start + $0, x: 0, y: 0, z: 1.0) }
    }

    private func hrStream(start: Int, durationS: Int, bpm: (Int) -> Int) -> [HRSample] {
        (0..<durationS).map { HRSample(ts: start + $0, bpm: bpm($0)) }
    }

    /// 8 h still run: 60 min of awake-in-bed HR (64 bpm) followed by 7 h of sleep HR (52 bpm).
    /// The trim must move onset forward to the settled sleep window and leave the wake end alone.
    private func movieThenSleep() -> (start: Int, end: Int, grav: [GravitySample], hr: [HRSample]) {
        let start = refMidnight + 22 * 3600
        let end = start + 8 * 3600
        let grav = stillGravity(start: start, durationS: end - start)
        let hr = hrStream(start: start, durationS: end - start) { $0 < 3600 ? 64 : 52 }
        return (start, end, grav, hr)
    }

    func testMovieThenSleepTrimsStillAwakeLeadIn() {
        let n = movieThenSleep()
        let sessions = SleepStager.detectSleep(hr: n.hr, gravity: n.grav, trimAwakeOnset: true)
        XCTAssertEqual(sessions.count, 1)
        let s = sessions[0]
        // The sustained 15-min median crosses the sleeping band (52 * 1.10 = 57.2) once more
        // than half of the window is settled sleep: minute 53 of the lead-in.
        XCTAssertEqual(s.start, n.start + 53 * 60)
        XCTAssertEqual(s.end, n.end - 1)
        XCTAssertGreaterThan(s.end - s.start, 6 * 3600)
    }

    func testDefaultFlagKeepsLeadInUntouched() {
        let n = movieThenSleep()
        let off = SleepStager.detectSleep(hr: n.hr, gravity: n.grav)
        XCTAssertEqual(off.count, 1)
        XCTAssertEqual(off[0].start, n.start)
        let on = SleepStager.detectSleep(hr: n.hr, gravity: n.grav, trimAwakeOnset: true)
        XCTAssertEqual(on.count, 1)
        XCTAssertGreaterThan(on[0].start, off[0].start)
    }

    func testTrimmedAndUntrimmedCallsDoNotCollideInMemoCache() {
        // Same streams, both orders: the memo key must include the trim flag.
        let n = movieThenSleep()
        let a1 = SleepStager.detectSleep(hr: n.hr, gravity: n.grav, trimAwakeOnset: true)
        let b = SleepStager.detectSleep(hr: n.hr, gravity: n.grav)
        let a2 = SleepStager.detectSleep(hr: n.hr, gravity: n.grav, trimAwakeOnset: true)
        XCTAssertEqual(a1, a2)
        XCTAssertEqual(b[0].start, n.start)
        XCTAssertEqual(a1[0].start, n.start + 53 * 60)
    }

    func testFlatElevatedNightIsNotTrimmed() {
        // Supplement / fever / alcohol era: HR is flat and elevated all night. The reference is
        // the run's OWN sleeping level, so there is no dip to trim toward and onset is untouched.
        let start = refMidnight + 22 * 3600
        let dur = 8 * 3600
        let grav = stillGravity(start: start, durationS: dur)
        let hr = hrStream(start: start, durationS: dur) { _ in 62 }
        let sessions = SleepStager.detectSleep(hr: hr, gravity: grav, trimAwakeOnset: true)
        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions[0].start, start)
        XCTAssertEqual(sessions[0].end, start + dur - 1)
    }

    func testTrimIsTraceable() {
        let n = movieThenSleep()
        var lines: [String] = []
        let sessions = SleepStager.detectSleep(hr: n.hr, gravity: n.grav, trimAwakeOnset: true,
                                               traceSink: { lines.append($0) })
        XCTAssertEqual(sessions.count, 1)
        let trimLine = lines.first { $0.contains("gate=onsetTrim") }
        XCTAssertNotNil(trimLine)
        XCTAssertTrue(trimLine?.contains("KEPT gate=onsetTrim") ?? false)
        XCTAssertTrue(trimLine?.contains("origStart=\(n.start)") ?? false)
        XCTAssertTrue(trimLine?.contains("newStart=\(n.start + 53 * 60)") ?? false)
        XCTAssertTrue(trimLine?.contains("trimmedMin=53") ?? false)
    }

    func testTracedAndUntracedTrimmedResultIdentical() {
        let n = movieThenSleep()
        let untraced = SleepStager.detectSleep(hr: n.hr, gravity: n.grav, trimAwakeOnset: true)
        var lines: [String] = []
        let traced = SleepStager.detectSleep(hr: n.hr, gravity: n.grav, trimAwakeOnset: true,
                                             traceSink: { lines.append($0) })
        XCTAssertEqual(untraced, traced)
        XCTAssertFalse(lines.contains { $0.contains("\u{2014}") })
    }

    func testNoHRLeavesGravityOnlyResultUnchanged() {
        let start = refMidnight + 22 * 3600
        let dur = 8 * 3600
        let grav = stillGravity(start: start, durationS: dur)
        let plain = SleepStager.detectSleep(gravity: grav)
        let trimmed = SleepStager.detectSleep(gravity: grav, trimAwakeOnset: true)
        XCTAssertEqual(plain, trimmed)
    }
}
