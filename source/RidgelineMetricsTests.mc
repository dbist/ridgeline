import Toybox.ActivityMonitor;
import Toybox.Lang;
import Toybox.Test;

(:test)
function temperatureRespectsUnitsAndObservationAge(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.formatTemperature(22.4, 10000, 10000, true).equals("72°") &&
        RidgelineMetrics.formatTemperature(-3.6, 5200, 10000, false).equals("-4°") &&
        RidgelineMetrics.formatTemperature(22, 2800, 10000, false).equals("22°") &&
        RidgelineMetrics.formatTemperature(22, 2799, 10000, false).equals("--") &&
        RidgelineMetrics.formatTemperature(null, 10000, 10000, false).equals("--") &&
        RidgelineMetrics.formatTemperature(22, null, 10000, false).equals("--") &&
        RidgelineMetrics.formatTemperature(22, 10001, 10000, false).equals("--");
}

(:test)
function lowBatteryMatchesDisplayedPercentage(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.isLowBattery(0.8) && RidgelineMetrics.isLowBattery(15) &&
        !RidgelineMetrics.isLowBattery(16);
}

// Cache freshness for the per-minute metric reads (issue #54). (:test) code
// is left out of normal builds; see CONTRIBUTING.md, "Running the unit tests".

(:test)
function cacheEmptyIsStale(logger as Test.Logger) as Lang.Boolean {
    return !RidgelineMetrics.isFresh(1000, null);
}

(:test)
function cacheFreshUntilSixtySeconds(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.isFresh(1000, 1000) &&
        RidgelineMetrics.isFresh(1059, 1000) &&
        !RidgelineMetrics.isFresh(1060, 1000);
}

// The clock moved back after the fetch: stale, even though now - at is
// below CACHE_SECS.
(:test)
function cacheStaleWhenClockMovesBack(logger as Test.Logger) as Lang.Boolean {
    return !RidgelineMetrics.isFresh(999, 1000) &&
        !RidgelineMetrics.isFresh(1000 - 3600, 1000) &&
        !RidgelineMetrics.sunCacheValid(999, 1000, 2000, true, true);
}

(:test)
function sunCacheValidBeforeEvent(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.sunCacheValid(1030, 1000, 1031, true, true);
}

// At the event itself the cache is stale, so RISE/SET flips on that frame
// rather than up to a minute later.
(:test)
function sunCacheStaleOnceEventPasses(logger as Test.Logger) as Lang.Boolean {
    return !RidgelineMetrics.sunCacheValid(1031, 1000, 1031, true, true);
}

// "--" has no event time: only age expires it, so a location that arrives
// later shows within a minute.
(:test)
function sunCacheWithoutEventExpiresByAge(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.sunCacheValid(1059, 1000, null, true, true) &&
        !RidgelineMetrics.sunCacheValid(1060, 1000, null, true, true);
}

(:test)
function sunCacheStaleWhenClockModeChanges(logger as Test.Logger) as Lang.Boolean {
    return !RidgelineMetrics.sunCacheValid(1010, 1000, 2000, true, false);
}

// Heart-rate history samples: null and INVALID_HR_SAMPLE are skipped (#74).
(:test)
function heartRateSampleValidity(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.validHeartRate(62) == 62 &&
        RidgelineMetrics.validHeartRate(null) == null &&
        RidgelineMetrics.validHeartRate(ActivityMonitor.INVALID_HR_SAMPLE) == null;
}

// A history sample stands in for live heart rate only while it is recent
// (#87): at the limit it counts, a second past it doesn't. heartRate()
// applies this on every read of its cached sample, not only on fetch, so
// the same sample read at 600 s and then 601 s goes from shown to "--".
(:test)
function heartRateHistoryAge(logger as Test.Logger) as Lang.Boolean {
    var when = 100000;
    return RidgelineMetrics.recentHeartRate(62, when, when + 60, 600) == 62 &&
        RidgelineMetrics.recentHeartRate(62, when, when + 600, 600) == 62 &&
        RidgelineMetrics.recentHeartRate(62, when, when + 601, 600) == null &&
        RidgelineMetrics.recentHeartRate(62, when, when + 86400, 600) == null &&
        RidgelineMetrics.HR_MAX_AGE_SECS == 600;
}

// Missing timestamps and timestamps beyond the bounded clock-skew allowance
// cannot establish freshness. Small skew is tolerated.
(:test)
function heartRateHistoryUnknownAge(logger as Test.Logger) as Lang.Boolean {
    var now = 100000;
    return RidgelineMetrics.recentHeartRate(62, null, now, 600) == null &&
        RidgelineMetrics.recentHeartRate(62, now + 30, now, 600) == 62 &&
        RidgelineMetrics.recentHeartRate(62, now + 61, now, 600) == null &&
        RidgelineMetrics.recentHeartRate(62, now - 3600, now, 600) == null &&
        RidgelineMetrics.recentHeartRate(
            ActivityMonitor.INVALID_HR_SAMPLE, now - 10, now, 600) == null &&
        RidgelineMetrics.recentHeartRate(null, now - 10, now, 600) == null;
}

// Exercise the same production cache read with the fetch cache still fresh:
// a sample 599 s old at fetch reads as 600 s old at +1, then 601 s at +2.
(:test)
function heartRateCachedSampleRechecked(logger as Test.Logger) as Lang.Boolean {
    var sampleWhen = 100000;
    var fetchedAt = sampleWhen + 599;
    var cachedBpm = 62;
    return RidgelineMetrics.isFresh(fetchedAt + 1, fetchedAt) &&
        RidgelineMetrics.cachedHeartRate(cachedBpm, sampleWhen,
            fetchedAt + 1) == 62 &&
        RidgelineMetrics.isFresh(fetchedAt + 2, fetchedAt) &&
        RidgelineMetrics.cachedHeartRate(cachedBpm, sampleWhen,
            fetchedAt + 2) == null;
}

// Altitude rounds to the nearest unit rather than truncating (#91).
(:test)
function fmtRoundedAltitude(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.fmtRounded(999.8).equals("1000") &&
        RidgelineMetrics.fmtRounded(12.4).equals("12") &&
        RidgelineMetrics.fmtRounded(-3.6).equals("-4") &&
        RidgelineMetrics.fmtRounded(250).equals("250") &&
        RidgelineMetrics.fmtRounded(null).equals("--") &&
        // Counts still truncate.
        RidgelineMetrics.fmt(999.8).equals("999");
}

(:test)
function compactBelowTenThousandUnchanged(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.compact("9999").equals("9999");
}

(:test)
function compactOneDecimalBelow99950(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.compact("10000").equals("10.0k") &&
        RidgelineMetrics.compact("12345").equals("12.3k") &&
        RidgelineMetrics.compact("99949").equals("99.9k");
}

// 99950..99999 would round to "100.0k" (six characters); use "100k".
(:test)
function compactIntegerFrom99950(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.compact("99950").equals("100k") &&
        RidgelineMetrics.compact("99999").equals("100k") &&
        RidgelineMetrics.compact("100000").equals("100k") &&
        RidgelineMetrics.compact("123456").equals("123k");
}

(:test)
function compactLeavesNonNumericAlone(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.compact("--").equals("--") &&
        RidgelineMetrics.compact("12:30").equals("12:30") &&
        RidgelineMetrics.compact("").equals("");
}

// The lookup for tomorrow's sunrise lands inside tomorrow whether today is
// 23, 24 or 25 hours long (issue #65), so after sunset on the day DST ends
// the face shows tomorrow's sunrise rather than today's.
(:test)
function sunTomorrowLookupIsInsideTomorrow(logger as Test.Logger) as Lang.Boolean {
    var midnight = 1000000;
    var lengths = [82800, 86400, 90000] as Lang.Array<Lang.Number>;
    for (var i = 0; i < lengths.size(); i++) {
        var tomorrowStart = midnight + lengths[i];
        var t = RidgelineMetrics.tomorrowLookup(midnight);
        // The shortest possible tomorrow is 23 hours.
        if (t < tomorrowStart || t >= tomorrowStart + 82800) {
            return false;
        }
    }
    return true;
}

// Which of today's events the face shows (issue #76). Times are seconds:
// a normal day rises at 1000 and sets at 5000.
(:test)
function sunNextBeforeRiseIsRise(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.nextSunEvent(500, 1000, 5000) ==
        RidgelineMetrics.SUN_RISE;
}

(:test)
function sunNextBetweenIsSet(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.nextSunEvent(3000, 1000, 5000) ==
            RidgelineMetrics.SUN_SET &&
        // At sunrise itself it has passed: strictly after now.
        RidgelineMetrics.nextSunEvent(1000, 1000, 5000) ==
            RidgelineMetrics.SUN_SET;
}

(:test)
function sunNextAfterSetIsNone(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.nextSunEvent(6000, 1000, 5000) ==
            RidgelineMetrics.SUN_NONE &&
        RidgelineMetrics.nextSunEvent(5000, 1000, 5000) ==
            RidgelineMetrics.SUN_NONE;
}

// Today's sunset falls after midnight, before today's sunrise: just after
// midnight the sunset is nearer, then the sunrise, then neither.
(:test)
function sunNextSetBeforeRise(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.nextSunEvent(300, 1800, 1000) ==
            RidgelineMetrics.SUN_SET &&
        RidgelineMetrics.nextSunEvent(1200, 1800, 1000) ==
            RidgelineMetrics.SUN_RISE &&
        RidgelineMetrics.nextSunEvent(2000, 1800, 1000) ==
            RidgelineMetrics.SUN_NONE;
}

// An unknown event is skipped; with neither known, SUN_NONE.
(:test)
function sunNextWithMissingEvent(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.nextSunEvent(500, null, 5000) ==
            RidgelineMetrics.SUN_SET &&
        RidgelineMetrics.nextSunEvent(6000, null, 5000) ==
            RidgelineMetrics.SUN_NONE &&
        RidgelineMetrics.nextSunEvent(500, 1000, null) ==
            RidgelineMetrics.SUN_RISE &&
        RidgelineMetrics.nextSunEvent(3000, 1000, null) ==
            RidgelineMetrics.SUN_NONE &&
        RidgelineMetrics.nextSunEvent(500, null, null) ==
            RidgelineMetrics.SUN_NONE;
}

(:test)
function sunNextTieKeepsRise(logger as Test.Logger) as Lang.Boolean {
    return RidgelineMetrics.nextSunEvent(500, 1000, 1000) ==
        RidgelineMetrics.SUN_RISE;
}

// The fallback applies the same choice to tomorrow's events. At 23:30, with
// tomorrow's sunset at 00:10 and sunrise at 05:45, the sunset is nearer.
(:test)
function sunNextTomorrowEarlierSet(logger as Test.Logger) as Lang.Boolean {
    var midnight = 86400;                    // tomorrow's local midnight
    var now      = midnight - 1800;          // 23:30 today
    return RidgelineMetrics.nextSunEvent(now, midnight + 20700,
            midnight + 600) == RidgelineMetrics.SUN_SET &&
        // A normal tomorrow still shows its sunrise.
        RidgelineMetrics.nextSunEvent(now, midnight + 20700,
            midnight + 61200) == RidgelineMetrics.SUN_RISE;
}

// Tomorrow's sunrise unknown (polar night) but its sunset known: SET.
(:test)
function sunNextTomorrowRiseMissing(logger as Test.Logger) as Lang.Boolean {
    var midnight = 86400;
    return RidgelineMetrics.nextSunEvent(midnight - 1800, null,
        midnight + 600) == RidgelineMetrics.SUN_SET;
}

// Status-row complication hold geometry (issue #61).
(:test)
function statusHoldLoneDotHasMinimumWidth(logger as Test.Logger) as Lang.Boolean {
    var box = RidgelineStatusLayout.holdBounds(280, 34, 140, 140);
    return box[0] <= 119 && box[2] >= 161;
}

(:test)
function statusHoldCoversWholeRowAboveDate(logger as Test.Logger) as Lang.Boolean {
    // Enduro 3: four icons 14px apart, date centred at 56 with a 34px font.
    var box = RidgelineStatusLayout.holdBounds(280, 34, 119, 161);
    return box[0] < 115 && box[2] > 165 &&
        box[1] <= 28 && box[3] >= 36 && box[3] < 39;
}

(:test)
function statusHoldBottomTracksDateFontHeight(logger as Test.Logger) as Lang.Boolean {
    var shortFont = RidgelineStatusLayout.holdBounds(280, 30, 140, 140);
    var tallFont = RidgelineStatusLayout.holdBounds(280, 36, 140, 140);
    return tallFont[3] < shortFont[3] && tallFont[3] < 38 && shortFont[3] < 41;
}
