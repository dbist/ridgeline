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
