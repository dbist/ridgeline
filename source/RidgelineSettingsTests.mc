import Toybox.Lang;
import Toybox.Test;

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
