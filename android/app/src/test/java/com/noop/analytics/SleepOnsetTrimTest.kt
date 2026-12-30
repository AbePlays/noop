package com.noop.analytics

import com.noop.data.GravitySample
import com.noop.data.HrSample
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * HR-gated onset trim: a still-awake lead-in (lying in bed watching a film) must not become
 * bedtime, while a flat/elevated-HR night with no dip to anchor to must be left alone.
 * Mirrors Swift `SleepOnsetTrimTests.swift`.
 */
class SleepOnsetTrimTest {
    private val dev = "test"
    // 2026-06-10 00:00:00 UTC.
    private val refMidnight = 1_749_513_600L

    private fun still(start: Long, durS: Int) =
        (0 until durS).map { GravitySample(deviceId = dev, ts = start + it, x = 0.0, y = 0.0, z = 1.0) }

    private fun hr(start: Long, durS: Int, bpm: (Int) -> Int) =
        (0 until durS).map { HrSample(deviceId = dev, ts = start + it, bpm = bpm(it)) }

    /** 8 h still run: 60 min of awake-in-bed HR (64 bpm) followed by 7 h of sleep HR (52 bpm). */
    private fun movieThenSleep(): Triple<Long, Long, Pair<List<GravitySample>, List<HrSample>>> {
        val start = refMidnight + 22 * 3600
        val end = start + 8 * 3600
        val grav = still(start, (end - start).toInt())
        val samples = hr(start, (end - start).toInt()) { if (it < 3600) 64 else 52 }
        return Triple(start, end, Pair(grav, samples))
    }

    @Test fun movieThenSleepTrimsStillAwakeLeadIn() {
        val (start, end, streams) = movieThenSleep()
        val sessions = SleepStager.detectSleep(
            hr = streams.second, gravity = streams.first, trimAwakeOnset = true)
        assertEquals(1, sessions.size)
        val s = sessions[0]
        // The sustained 15-min median crosses the sleeping band (52 * 1.10 = 57.2) once more
        // than half of the window is settled sleep: minute 53 of the lead-in.
        assertEquals(start + 53 * 60, s.start)
        assertEquals(end - 1, s.end)
        assertTrue(s.end - s.start > 6 * 3600)
    }

    @Test fun defaultFlagKeepsLeadInUntouched() {
        val (start, _, streams) = movieThenSleep()
        val off = SleepStager.detectSleep(hr = streams.second, gravity = streams.first)
        assertEquals(1, off.size)
        assertEquals(start, off[0].start)
        val on = SleepStager.detectSleep(
            hr = streams.second, gravity = streams.first, trimAwakeOnset = true)
        assertEquals(1, on.size)
        assertTrue(on[0].start > off[0].start)
    }

    @Test fun trimmedAndUntrimmedCallsDoNotCollideInMemoCache() {
        // Same streams, both orders: the memo key must include the trim flag.
        val (start, _, streams) = movieThenSleep()
        val a1 = SleepStager.detectSleep(hr = streams.second, gravity = streams.first, trimAwakeOnset = true)
        val b = SleepStager.detectSleep(hr = streams.second, gravity = streams.first)
        val a2 = SleepStager.detectSleep(hr = streams.second, gravity = streams.first, trimAwakeOnset = true)
        assertEquals(a1, a2)
        assertEquals(start, b[0].start)
        assertEquals(start + 53 * 60, a1[0].start)
    }

    @Test fun flatElevatedNightIsNotTrimmed() {
        // Supplement / fever / alcohol era: HR is flat and elevated all night. The reference is
        // the run's OWN sleeping level, so there is no dip to trim toward and onset is untouched.
        val start = refMidnight + 22 * 3600
        val dur = 8 * 3600
        val grav = still(start, dur)
        val samples = hr(start, dur) { 62 }
        val sessions = SleepStager.detectSleep(
            hr = samples, gravity = grav, trimAwakeOnset = true)
        assertEquals(1, sessions.size)
        assertEquals(start, sessions[0].start)
        assertEquals(start + dur - 1, sessions[0].end)
    }

    @Test fun trimIsTraceable() {
        val (start, _, streams) = movieThenSleep()
        val lines = ArrayList<String>()
        val sessions = SleepStager.detectSleep(
            hr = streams.second, gravity = streams.first, trimAwakeOnset = true,
            traceSink = { lines.add(it) })
        assertEquals(1, sessions.size)
        val trimLine = lines.firstOrNull { it.contains("gate=onsetTrim") }
        assertNotNull(trimLine)
        val line = trimLine!!
        assertTrue(line.contains("KEPT gate=onsetTrim"))
        assertTrue(line.contains("origStart=$start"))
        assertTrue(line.contains("newStart=${start + 53 * 60}"))
        assertTrue(line.contains("trimmedMin=53"))
    }

    @Test fun tracedAndUntracedTrimmedResultIdentical() {
        val (_, _, streams) = movieThenSleep()
        val untraced = SleepStager.detectSleep(
            hr = streams.second, gravity = streams.first, trimAwakeOnset = true)
        val lines = ArrayList<String>()
        val traced = SleepStager.detectSleep(
            hr = streams.second, gravity = streams.first, trimAwakeOnset = true,
            traceSink = { lines.add(it) })
        assertEquals(untraced, traced)
        assertFalse(lines.any { it.contains("\u2014") })
    }

    @Test fun noHrLeavesGravityOnlyResultUnchanged() {
        val start = refMidnight + 22 * 3600
        val dur = 8 * 3600
        val grav = still(start, dur)
        val plain = SleepStager.detectSleep(gravity = grav)
        val trimmed = SleepStager.detectSleep(gravity = grav, trimAwakeOnset = true)
        assertEquals(plain, trimmed)
    }
}
