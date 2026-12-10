import Toybox.ActivityMonitor;
import Toybox.Lang;
import Toybox.Test;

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
