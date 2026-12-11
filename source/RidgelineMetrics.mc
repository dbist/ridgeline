import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Weather;

// The metrics a column can show (issue #20), and how to read each one.
//
// Ids are stored in the LeftMetric/MiddleMetric/RightMetric properties, so
// they are append-only: never renumber or reuse one, or a saved choice
// silently changes meaning. Keep settings.xml's list entries in step.
module RidgelineMetrics {

    const HEART_RATE   = 0;
    const STEPS        = 1;
    const BATTERY      = 2;
    const BODY_BATTERY = 3;
    const STRESS       = 4;
    const CALORIES     = 5;
    const FLOORS       = 6;
    const INTENSITY    = 7;
    // Enduro 3 data (issue #19).
    const SOLAR        = 8;
    const BATTERY_DAYS = 9;
    const SUN_EVENT    = 10;
    const ALTITUDE     = 11;
    const TEMPERATURE  = 12;
    const LAST_ID      = TEMPERATURE;

    const SOLAR_COLOR  = 0xFFAA00;

    const COLUMN_KEYS     = ["LeftMetric", "MiddleMetric", "RightMetric"] as Array<String>;
    const COLUMN_DEFAULTS = [HEART_RATE, STEPS, BATTERY] as Array<Number>;

    const LOW_BATTERY = 0xFF0000;
    const LOW_BATTERY_PCT = 15;

    function isLowBattery(percent as Numeric) as Boolean {
        return percent.toNumber() <= LOW_BATTERY_PCT;
    }

    // Picker order: what the menu lists, top to bottom.
    function ids() as Lang.Array<Lang.Number> {
        return [HEART_RATE, STEPS, BATTERY, BODY_BATTERY, STRESS, CALORIES,
                FLOORS, INTENSITY, SOLAR, BATTERY_DAYS, SUN_EVENT, ALTITUDE, TEMPERATURE];
    }

    function names() as Lang.Array<Lang.ResourceId> {
        return [
            Rez.Strings.MetricHeartRate, Rez.Strings.MetricSteps,
            Rez.Strings.MetricBattery, Rez.Strings.MetricBodyBattery,
            Rez.Strings.MetricStress, Rez.Strings.MetricCalories,
            Rez.Strings.MetricFloors, Rez.Strings.MetricIntensity,
            Rez.Strings.MetricSolar, Rez.Strings.MetricBatteryDays,
            Rez.Strings.MetricSunEvent, Rez.Strings.MetricAltitude, Rez.Strings.MetricTemperature
        ];
    }

    function columnTitles() as Lang.Array<Lang.ResourceId> {
        return [Rez.Strings.LeftMetricTitle, Rez.Strings.MiddleMetricTitle,
                Rez.Strings.RightMetricTitle];
    }

    function isValid(id as Object or Null) as Lang.Boolean {
        return (id instanceof Lang.Number) && id >= 0 && id <= LAST_ID;
    }

    // Values that change every few minutes at most are fetched at most once
    // per CACHE_SECS rather than every frame (issues #35, #54). *At is the
    // fetch time in seconds (Time.now().value()), null before the first.
    const CACHE_SECS = 60;
    var hrHistory     as Number or Null  = null;  // heart-rate history fallback
    var hrHistoryAt   as Number or Null  = null;
    var hrHistoryWhen as Number or Null  = null;  // that sample's time in seconds, or null
    var elevHistory   as Numeric or Null = null;  // elevation history fallback, metres
    var elevHistoryAt as Number or Null  = null;
    var bodyBattery   as Numeric or Null = null;  // latest(:getBodyBatteryHistory)
    var bodyBatteryAt as Number or Null  = null;
    var stressHist    as Numeric or Null = null;  // latest(:getStressHistory)
    var stressHistAt  as Number or Null  = null;
    var sunCache      as Array or Null   = null;  // sunEvent() result
    var sunAt         as Number or Null  = null;
    var sunUntil      as Number or Null  = null;  // the cached event's time in seconds, or null
    var sun24         as Boolean or Null = null;  // is24Hour the cached text was built with
    const WEATHER_MAX_AGE_SECS = 7200;
    var weatherCelsius as Numeric or Null = null;
    var weatherWhen    as Number or Null = null;
    var weatherAt      as Number or Null = null;

    // A value fetched at `at` can still be used at `now`. A negative age
    // means the clock moved back (a manual change or a time sync): treat
    // that as stale, or the value would stick until the clock caught up.
    function isFresh(now as Lang.Number, at as Number or Null) as Lang.Boolean {
        return at != null && now >= at && now - at < CACHE_SECS;
    }

    // The cached sunEvent() can still be used: fresh, its event not yet
    // passed (so RISE/SET flips on time, not up to a minute late), and built
    // for the same 12/24-hour mode.
    function sunCacheValid(now as Lang.Number, at as Number or Null,
            until as Number or Null, cached24 as Boolean or Null,
            is24Hour as Lang.Boolean) as Lang.Boolean {
        return isFresh(now, at) && (until == null || now < until) &&
            cached24 == is24Hour;
    }

    // Labels stay within five characters so three columns fit. info, stats
    // and settings are the frame's single ActivityMonitor.getInfo(),
    // System.getSystemStats() and System.getDeviceSettings() reads.
    function read(id as Lang.Number, info as ActivityMonitor.Info,
            stats as System.Stats, settings as System.DeviceSettings) as Lang.Array {
        var m = readFull(id, info, stats, settings);
        return [m[0], m[1], m[2], compact(m[0] as String)];
    }

    // "12345" -> "12.3k", "123456" -> "123k"; anything shorter, or not a
    // plain number, unchanged.
    function compact(text as Lang.String) as Lang.String {
        var n = text.toNumber();
        if (n == null || n < 10000 || !n.toString().equals(text)) {
            return text;
        }
        if (n >= 100000) {
            return (n / 1000).format("%d") + "k";   // "123k", not "123.5k"
        }
        if (n >= 99950) {
            return "100k";   // "%.1f" would round these up to "100.0k"
        }
        return (n / 1000.0).format("%.1f") + "k";
    }

    function readFull(id as Lang.Number, info as ActivityMonitor.Info,
            stats as System.Stats, settings as System.DeviceSettings) as Lang.Array {
        var white = Graphics.COLOR_WHITE;

        if (id == HEART_RATE) {
            return [fmt(heartRate()), "BPM", white];
        }
        if (id == STEPS) {
            return [fmt(info.steps), "STEPS", white];
        }
        if (id == BATTERY) {
            var battery = stats.battery;
            var pct = battery.toNumber();
            return [pct.format("%d") + "%", "BATT",
                    isLowBattery(battery) ? LOW_BATTERY : white];
        }
        if (id == BODY_BATTERY) {
            var now = Time.now().value();
            if (!isFresh(now, bodyBatteryAt)) {
                bodyBattery   = latest(:getBodyBatteryHistory);
                bodyBatteryAt = now;
            }
            return [fmt(bodyBattery), "BODY", white];
        }
        if (id == STRESS) {
            var stress = (info has :stressScore) ? info.stressScore : null;
            if (stress != null && (stress < 0 || stress > 100)) {
                stress = null;   // out-of-range sentinel: use the history fallback
            }
            if (stress == null) {
                var now = Time.now().value();
                if (!isFresh(now, stressHistAt)) {
                    stressHist   = latest(:getStressHistory);
                    stressHistAt = now;
                }
                stress = stressHist;
            }
            return [fmt(stress), "STRS", white];
        }
        if (id == CALORIES) {
            return [fmt(info.calories), "KCAL", white];
        }
        if (id == FLOORS) {
            return [fmt((info has :floorsClimbed) ? info.floorsClimbed : null),
                    "FLRS", white];
        }
        if (id == INTENSITY) {
            // Intensity minutes are a weekly goal on Garmin watches.
            var week = (info has :activeMinutesWeek) ? info.activeMinutesWeek : null;
            return [fmt((week == null) ? null : week.total), "INTNS", white];
        }
        if (id == SOLAR) {
            // Solar input now, 0-100 %. Gold so it reads as sunlight.
            var sun = (stats has :solarIntensity) ? stats.solarIntensity : null;
            if (sun != null && sun < 0) { sun = null; }
            return [(sun == null) ? "--" : sun.format("%d") + "%", "SOLAR", SOLAR_COLOR];
        }
        if (id == BATTERY_DAYS) {
            var days = (stats has :batteryInDays) ? stats.batteryInDays : null;
            // A Float. Whole days floor (23.7 -> 23), but under one day
            // shows "<1": flooring to "0" would read as a dead battery.
            if (days != null && days > 0 && days < 1) {
                return ["<1", "DAYS", white];
            }
            return [fmt(days), "DAYS", white];
        }
        if (id == SUN_EVENT) {
            return sunEvent(settings.is24Hour);
        }
        if (id == ALTITUDE) {
            return [fmtRounded(altitude(settings)), "ALT", white];
        }
        if (id == TEMPERATURE) {
            return [temperature(settings.temperatureUnits == System.UNIT_STATUTE), "TEMP", white];
        }
        return ["--", "", white];
    }

    // The system complication behind a metric, for tap-to-open (issue #21),
    // or null. label disambiguates the sun event (RISE or SET). Battery days
    // has no complication of its own, so it opens the battery one.
    function complicationType(id as Lang.Number,
            label as Lang.String) as Complications.Type or Null {
        if (!(Toybox has :Complications)) {
            return null;
        }
        if (id == HEART_RATE)   { return Complications.COMPLICATION_TYPE_HEART_RATE; }
        if (id == STEPS)        { return Complications.COMPLICATION_TYPE_STEPS; }
        if (id == BATTERY ||
            id == BATTERY_DAYS) { return Complications.COMPLICATION_TYPE_BATTERY; }
        if (id == BODY_BATTERY) { return Complications.COMPLICATION_TYPE_BODY_BATTERY; }
        if (id == STRESS)       { return Complications.COMPLICATION_TYPE_STRESS; }
        if (id == CALORIES)     { return Complications.COMPLICATION_TYPE_CALORIES; }
        if (id == FLOORS)       { return Complications.COMPLICATION_TYPE_FLOORS_CLIMBED; }
        if (id == INTENSITY)    { return Complications.COMPLICATION_TYPE_INTENSITY_MINUTES; }
        if (id == SOLAR)        { return Complications.COMPLICATION_TYPE_SOLAR_INPUT; }
        if (id == ALTITUDE)     { return Complications.COMPLICATION_TYPE_ALTITUDE; }
        if (id == TEMPERATURE)  { return Complications.COMPLICATION_TYPE_CURRENT_WEATHER; }
        if (id == SUN_EVENT) {
            return label.equals("SET")
                ? Complications.COMPLICATION_TYPE_SUNSET
                : Complications.COMPLICATION_TYPE_SUNRISE;
        }
        return null;
    }

    // Next sunrise or sunset, whichever comes first: ["6:58", "RISE", white]
    // or ["16:41", "SET", white]. Needs a location, from the last weather
    // observation or else the last activity fix; "--" without one. Both are
    // null without the Positioning permission, which only exposes those
    // cached fixes (it does not turn on GPS).
    function sunEvent(is24Hour as Lang.Boolean) as Lang.Array {
        var now = Time.now().value();
        if (!sunCacheValid(now, sunAt, sunUntil, sun24, is24Hour)) {
            var e = sunEventFetch(is24Hour);
            sunCache = [e[0], e[1], e[2]];
            sunUntil = e[3] as Number or Null;
            sunAt    = now;
            sun24    = is24Hour;
        }
        return sunCache as Lang.Array;
    }

    // Which of a day's events to show (issue #76).
    const SUN_NONE = 0;  // neither is known and still ahead
    const SUN_RISE = 1;
    const SUN_SET  = 2;

    // [text, label, colour, event time in seconds or null]. Today's next
    // event, else tomorrow's (sunset can come first there too), else "--".
    function sunEventFetch(is24Hour as Lang.Boolean) as Lang.Array {
        var white = Graphics.COLOR_WHITE;
        var none  = ["--", "RISE", white, null];
        if (!(Toybox has :Weather) || !(Weather has :getSunrise) ||
            !(Weather has :getSunset)) {
            return none;
        }
        var loc = location();
        if (loc == null) {
            return none;
        }

        var now   = Time.now();
        var today = Time.today();
        var e = sunEventOn(loc, today, now, is24Hour);
        if (e != null) {
            return e;
        }
        var tomorrow = new Time.Moment(tomorrowLookup(today.value()));
        e = sunEventOn(loc, tomorrow, now, is24Hour);
        return (e == null) ? none : e;
    }

    // The sunrise or sunset of the day containing `day` that nextSunEvent
    // picks, as sunEventFetch's array, or null if neither is ahead of now.
    function sunEventOn(loc as Position.Location, day as Time.Moment,
            now as Time.Moment, is24Hour as Lang.Boolean) as Lang.Array or Null {
        var rise = Weather.getSunrise(loc, day);
        var set  = Weather.getSunset(loc, day);
        var pick = nextSunEvent(now.value(),
            (rise == null) ? null : rise.value(),
            (set == null) ? null : set.value());
        if (pick == SUN_RISE && rise != null) {
            return [clock(rise, is24Hour), "RISE", Graphics.COLOR_WHITE, rise.value()];
        }
        if (pick == SUN_SET && set != null) {
            return [clock(set, is24Hour), "SET", Graphics.COLOR_WHITE, set.value()];
        }
        return null;
    }

    // The earliest of a day's sunrise and sunset (seconds, null if unknown)
    // still strictly after now, or SUN_NONE. Usually sunrise comes first,
    // but at high latitudes or in unusual timezones a day's sunset can fall
    // after its local midnight and before its sunrise: at 00:05 that sunset
    // is nearer, and so it is at 23:30 the evening before. A tie keeps
    // sunrise.
    function nextSunEvent(now as Lang.Number, rise as Number or Null,
            set as Number or Null) as Lang.Number {
        if (rise != null && rise > now) {
            if (set != null && set > now && set < rise) {
                return SUN_SET;
            }
            return SUN_RISE;
        }
        if (set != null && set > now) {
            return SUN_SET;
        }
        return SUN_NONE;
    }

    // A moment well inside tomorrow, in seconds: today's local midnight plus
    // 36 hours. Plus one day is not enough: on the 25-hour day when DST ends
    // it is still 23:00 today, and the "next" sunrise is today's (issue #65).
    const TOMORROW_LOOKUP_SECS = 129600;

    function tomorrowLookup(todayMidnight as Lang.Number) as Lang.Number {
        return todayMidnight + TOMORROW_LOOKUP_SECS;
    }

    function location() as Position.Location or Null {
        if (Toybox has :Weather) {
            var cond = Weather.getCurrentConditions();
            if (cond != null && cond.observationLocationPosition != null) {
                return cond.observationLocationPosition;
            }
        }
        // Declared non-null, but kept guarded like the other reads.
        var activity = Activity.getActivityInfo() as Activity.Info or Null;
        if (activity == null) {
            return null;
        }
        return activity.currentLocation;
    }

    // "16:41" in 24-hour mode, "4:41" in 12-hour mode (no AM/PM: RISE and
    // SET already say which half of the day it is).
    function clock(moment as Time.Moment, is24Hour as Lang.Boolean) as Lang.String {
        var t = Gregorian.info(moment, Time.FORMAT_SHORT);
        var hour = t.hour;
        if (!is24Hour) {
            hour = hour % 12;
            if (hour == 0) { hour = 12; }
        }
        return hour.format("%d") + ":" + t.min.format("%02d");
    }

    function temperature(fahrenheit as Boolean) as String {
        var now = Time.now().value();
        if (!isFresh(now, weatherAt)) {
            var conditions = Weather.getCurrentConditions();
            weatherCelsius = (conditions == null) ? null : conditions.temperature;
            var observation = (conditions == null) ? null : conditions.observationTime;
            weatherWhen = (observation == null) ? null : observation.value();
            weatherAt = now;
        }
        return formatTemperature(weatherCelsius, weatherWhen, now, fahrenheit);
    }

    function formatTemperature(celsius as Numeric or Null, observed as Number or Null,
            now as Number, fahrenheit as Boolean) as String {
        if (celsius == null || observed == null || observed > now ||
                now - observed > WEATHER_MAX_AGE_SECS) {
            return "--";
        }
        var degrees = fahrenheit ? (celsius * 1.8) + 32 : celsius;
        return fmtRounded(degrees) + "°";
    }

    // Altitude in the watch's elevation units: metres, or feet for statute.
    function altitude(settings as System.DeviceSettings) as Numeric or Null {
        var metres = null as Numeric or Null;
        var activity = Activity.getActivityInfo();
        if (activity != null && activity.altitude != null) {
            metres = activity.altitude as Numeric or Null;
        } else {
            var now = Time.now().value();
            if (!isFresh(now, elevHistoryAt)) {
                elevHistory   = elevationHistory();
                elevHistoryAt = now;
            }
            metres = elevHistory;
        }
        if (metres == null) {
            return null;
        }
        if (settings.elevationUnits == System.UNIT_STATUTE) {
            return metres * 3.28084;
        }
        return metres;
    }

    // Newest non-null elevation (metres) from the last few history samples,
    // or null. The newest slot is often null outside a GPS activity.
    function elevationHistory() as Numeric or Null {
        if (!(Toybox has :SensorHistory) || !(SensorHistory has :getElevationHistory)) {
            return null;
        }
        try {
            var iter = SensorHistory.getElevationHistory(
                { :period => 10, :order => SensorHistory.ORDER_NEWEST_FIRST });
            if (iter == null) {
                return null;
            }
            for (var sample = iter.next(); sample != null; sample = iter.next()) {
                var d = sample.data;
                if (d != null) {
                    return d as Numeric;
                }
            }
        } catch (e) {
            // Elevation history unavailable on this device.
        }
        return null;
    }

    function fmt(value as Numeric or Null) as Lang.String {
        return (value == null) ? "--" : value.toNumber().format("%d");
    }

    // Like fmt, but to the nearest whole number rather than truncated, for
    // measurements such as altitude: 999.8 m shows as 1000, not 999 (#91).
    // Counts (steps, floors, calories) keep fmt.
    function fmtRounded(value as Numeric or Null) as Lang.String {
        if (value == null) {
            return "--";
        }
        return Math.round(value.toFloat()).toNumber().format("%d");
    }

    // Live heart rate, else the most recent sample from the daily history.
    // The live value is read every frame; the history fallback at most once
    // a minute, since its samples are minutes apart anyway.
    function heartRate() as Number or Null {
        var activity = Activity.getActivityInfo();
        if (activity != null && activity.currentHeartRate != null) {
            return activity.currentHeartRate;
        }

        var now = Time.now().value();
        if (!isFresh(now, hrHistoryAt)) {
            var h = heartRateHistory(now);
            hrHistory     = (h == null) ? null : h[0] as Number;
            hrHistoryWhen = (h == null) ? null : h[1] as Number or Null;
            hrHistoryAt   = now;
        }
        // Re-check the age on every read, not only when fetching: a sample
        // fetched just inside the limit would otherwise show for up to
        // CACHE_SECS past it.
        return cachedHeartRate(hrHistory, hrHistoryWhen, now);
    }

    // A heart-rate history sample value if it is a real reading, else null.
    function validHeartRate(hr as Number or Null) as Number or Null {
        return (hr != null && hr != ActivityMonitor.INVALID_HR_SAMPLE) ? hr : null;
    }

    // How old a history sample may be and still stand in for a live reading
    // (#87). Older than this, the watch has most likely come off the wrist,
    // and an old reading shown as current would mislead.
    const HR_MAX_AGE_SECS = 600;

    // Allow small device clock skew, but reject undated samples and samples
    // too far in the future: neither can safely prove freshness.
    const HR_MAX_FUTURE_SECS = 60;

    // Valid only when its timestamp proves it is recent, allowing a small
    // bounded clock skew (all times in seconds).
    function recentHeartRate(hr as Number or Null, when as Number or Null,
            now as Lang.Number, maxAge as Lang.Number) as Number or Null {
        if (when == null || when - now > HR_MAX_FUTURE_SECS || now - when > maxAge) {
            return null;
        }
        return validHeartRate(hr);
    }

    // The cache read path deliberately rechecks sample age on every frame.
    function cachedHeartRate(hr as Number or Null, when as Number or Null,
            now as Lang.Number) as Number or Null {
        return recentHeartRate(hr, when, now, HR_MAX_AGE_SECS);
    }

    // Newest valid, recent heart rate from the last few history samples, as
    // [bpm, sample time in seconds or null], or null: the newest slot alone
    // is often INVALID_HR_SAMPLE.
    function heartRateHistory(now as Lang.Number) as Lang.Array or Null {
        try {
            var history = ActivityMonitor.getHeartRateHistory(5, true);
            if (history != null) {
                for (var sample = history.next(); sample != null; sample = history.next()) {
                    var moment = sample.when;
                    var when = (moment == null) ? null : moment.value();
                    var hr = recentHeartRate(sample.heartRate, when, now,
                        HR_MAX_AGE_SECS);
                    if (hr != null) {
                        return [hr, when];
                    }
                }
            }
        } catch (e) {
            // Heart-rate history unavailable on this device.
        }
        return null;
    }

    // Most recent valid (0-100) sample from a SensorHistory series, or null.
    // Looks back a few samples: the newest slot is often null between
    // readings or while the watch is off-wrist.
    function latest(method as Lang.Symbol) as Numeric or Null {
        if (!(Toybox has :SensorHistory) || !(SensorHistory has method)) {
            return null;
        }
        try {
            var opts = { :period => 10, :order => SensorHistory.ORDER_NEWEST_FIRST };
            var iter = (method == :getBodyBatteryHistory)
                ? SensorHistory.getBodyBatteryHistory(opts)
                : SensorHistory.getStressHistory(opts);
            for (var sample = iter.next(); sample != null; sample = iter.next()) {
                var d = sample.data;
                if (d != null && d >= 0 && d <= 100) {
                    return d;
                }
            }
            return null;
        } catch (e) {
            return null;
        }
    }
}
