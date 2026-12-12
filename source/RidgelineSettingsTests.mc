import Toybox.Application;
import Toybox.Lang;
import Toybox.Test;

(:test)
function secondsPowerSaverIsOptIn(logger as Test.Logger) as Lang.Boolean {
    return ridgelineSecondsVisible(true, false, true, true) &&
        ridgelineSecondsVisible(true, true, false, false) &&
        !ridgelineSecondsVisible(true, true, true, false) &&
        !ridgelineSecondsVisible(true, true, false, true) &&
        !ridgelineSecondsVisible(false, false, false, false);
}

// The shared settings reader (issue #64). (:test) code is left out of normal
// builds; see CONTRIBUTING.md, "Running the unit tests".

(:test)
function settingMissingUsesFallback(logger as Test.Logger) as Lang.Boolean {
    return (ridgelineCoerceSetting(null, 3) as Lang.Number) == 3 &&
        true.equals(ridgelineCoerceSetting(null, true));
}

(:test)
function settingWrongTypeUsesFallback(logger as Test.Logger) as Lang.Boolean {
    return (ridgelineCoerceSetting("x", 5) as Lang.Number) == 5 &&
        true.equals(ridgelineCoerceSetting(1, true));
}

(:test)
function settingFloatBecomesNumber(logger as Test.Logger) as Lang.Boolean {
    var v = ridgelineCoerceSetting(7.9, 5);
    return (v instanceof Lang.Number) && (v as Lang.Number) == 7;
}

(:test)
function accentListedColorIsKept(logger as Test.Logger) as Lang.Boolean {
    return ridgelineAccentOrDefault(0x00AAFF) == 0x00AAFF &&
        ridgelineAccentOrDefault(0xFFFFFF) == 0xFFFFFF;
}

(:test)
function accentUnknownColorFallsBack(logger as Test.Logger) as Lang.Boolean {
    return ridgelineAccentOrDefault(0x000000) == 0xFF5500 &&
        ridgelineAccentOrDefault(null) == 0xFF5500 &&
        ridgelineAccentOrDefault("red") == 0xFF5500;
}

(:test)
function dateFormatDefaultKeepsLegacyText(logger as Test.Logger) as Lang.Boolean {
    var preset = RidgelineDateFormat.orDefault(null);
    return preset == 0 &&
        RidgelineDateFormat.formatDate(preset, "sat", 12, "dec").equals("SAT  12 DEC") &&
        RidgelineDateFormat.formatDate(preset, "sat", 5, "dec").equals("SAT  05 DEC");
}

(:test)
function dateFormatConcisePresetsKeepLocaleMonth(logger as Test.Logger) as Lang.Boolean {
    var monthDay = RidgelineDateFormat.orDefault(1);
    var dayMonth = RidgelineDateFormat.orDefault(2);
    return RidgelineDateFormat.formatDate(monthDay, "sat", 12, "dec").equals("DEC 12") &&
        RidgelineDateFormat.formatDate(dayMonth, "sat", 12, "dec").equals("12 DEC") &&
        RidgelineDateFormat.formatDate(monthDay, "sam.", 5, "dez.").equals("DEZ. 5") &&
        RidgelineDateFormat.formatDate(dayMonth, "sam.", 5, "dez.").equals("5 DEZ.");
}

(:test)
function dateFormatInvalidSettingUsesDefault(logger as Test.Logger) as Lang.Boolean {
    var preset = RidgelineDateFormat.orDefault(99);
    return preset == RidgelineDateFormat.DEFAULT &&
        RidgelineDateFormat.orDefault(null) == preset &&
        RidgelineDateFormat.orDefault(-1) == preset &&
        RidgelineDateFormat.orDefault("1") == preset &&
        RidgelineDateFormat.orDefault(1.5) == preset &&
        RidgelineDateFormat.orDefault(2.0000000001d) == preset &&
        RidgelineDateFormat.orDefault(3L) == preset &&
        RidgelineDateFormat.orDefault(4294967297L) == preset &&
        RidgelineDateFormat.orDefault(4294967298.0d) == preset &&
        RidgelineDateFormat.orDefault(1L) == RidgelineDateFormat.MONTH_DAY &&
        RidgelineDateFormat.orDefault(1.0) == RidgelineDateFormat.MONTH_DAY &&
        RidgelineDateFormat.orDefault(2.0d) == RidgelineDateFormat.DAY_MONTH &&
        RidgelineDateFormat.formatDate(preset, "sat", 12, "dec").equals("SAT  12 DEC");
}

// Reset to defaults (issue #100). scripts/check-resources.sh checks the list
// against properties.xml; these check it against the face's own readers.

(:test)
function resetDefaultsAreValidSettings(logger as Test.Logger) as Lang.Boolean {
    var keys = RidgelineDefaults.keys();
    var values = RidgelineDefaults.values();
    if (keys.size() != values.size()) {
        return false;
    }
    var columns = RidgelineMetrics.COLUMN_KEYS;
    for (var i = 0; i < keys.size(); i++) {
        var key = keys[i];
        var value = values[i];
        for (var j = 0; j < i; j++) {
            if (keys[j].equals(key)) {
                logger.debug("duplicate " + key);
                return false;
            }
        }
        var ok = value instanceof Lang.Boolean;
        if (key.equals("AccentColor")) {
            ok = value.equals(ridgelineAccentOrDefault(value));
        } else if (key.equals("RingSource")) {
            ok = value.equals(RidgelineRing.STEPS);
        } else if (key.equals("DateFormat")) {
            ok = (value instanceof Lang.Number) &&
                value.equals(RidgelineDateFormat.DEFAULT);
        } else {
            for (var c = 0; c < columns.size(); c++) {
                if (columns[c].equals(key)) {
                    ok = value.equals(RidgelineMetrics.COLUMN_DEFAULTS[c]);
                }
            }
        }
        if (!ok) {
            logger.debug("bad default for " + key);
            return false;
        }
    }
    return true;
}

// Mutates the stored settings, then puts back what was there before, even when
// a check fails or throws, and reloads them once.
(:test)
function resetWritesEveryDefault(logger as Test.Logger) as Lang.Boolean {
    var keys = RidgelineDefaults.keys();
    var values = RidgelineDefaults.values();
    var saved = [] as Lang.Array<Properties.ValueType or Null>;
    for (var i = 0; i < keys.size(); i++) {
        saved.add(ridgelineReadProperty(keys[i]));
    }
    var ok = false;
    try {
        Application.Properties.setValue("DateFormat", RidgelineDateFormat.DAY_MONTH);
        Application.Properties.setValue("SaveSecondsPower", true);
        Application.Properties.setValue("ShowSeconds", false);
        Application.Properties.setValue("AccentColor", 0x00AAFF);
        ridgelineResetSettings();
        ok = true;
        for (var i = 0; i < keys.size(); i++) {
            if (!values[i].equals(Application.Properties.getValue(keys[i]))) {
                logger.debug("not reset: " + keys[i]);
                ok = false;
            }
        }
        var dateFormat = Application.Properties.getValue("DateFormat");
        ok = ok && (dateFormat instanceof Lang.Number) &&
            dateFormat == RidgelineDateFormat.DEFAULT &&
            ridgelineDateFormat() == RidgelineDateFormat.DEFAULT &&
            false.equals(Application.Properties.getValue("SaveSecondsPower")) &&
            ridgelineAccentColor() == 0xFF5500;
    } catch (e) {
        logger.debug("reset threw");
        ok = false;
    } finally {
        for (var i = 0; i < keys.size(); i++) {
            var value = saved[i];
            if (value != null) {
                Application.Properties.setValue(keys[i], value);
            }
        }
        Application.getApp().onSettingsChanged();
    }
    return ok;
}
