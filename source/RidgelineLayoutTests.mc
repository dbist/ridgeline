import Toybox.Lang;
import Toybox.Test;

// Seconds box against the goal ring (issue #70), with the Enduro 3's
// metrics: 280x280, FONT_NUMBER_HOT 107px, FONT_TINY 30px, the time centred
// at cy - h*0.05 = 126. The box is then rows 143..172. The pair width of 29
// is estimated from screenshot.png, not measured. (:test) code is left out of
// normal builds; see CONTRIBUTING.md, "Running the unit tests".

// At the box's bottom edge (y 173, 33px below the centre) the ring's inner
// chord less margin ends at 140 + sqrt(129^2 - 33^2) = 264.7, well inside the
// old clamp of w - 8 = 272.
(:test)
function layoutRingRightAtSecondsRow(logger as Test.Logger) as Lang.Boolean {
    var r = RidgelineLayout.ringRight(280, 140, 143, 173);
    if (r == null) {
        return false;
    }
    var v = r as Lang.Numeric;
    return v > 264.70 && v < 264.72;
}

// The edge further from the centre sets the limit, above or below it.
(:test)
function layoutRingRightUsesFurthestEdge(logger as Test.Logger) as Lang.Boolean {
    var below = RidgelineLayout.ringRight(280, 140, 143, 173);
    var above = RidgelineLayout.ringRight(280, 140, 107, 137);
    var span  = RidgelineLayout.ringRight(280, 140, 130, 173);
    var mid   = RidgelineLayout.ringRight(280, 140, 140, 140);
    if (below == null || above == null || span == null || mid == null) {
        return false;
    }
    return (below as Lang.Numeric) == (above as Lang.Numeric)
        && (span as Lang.Numeric) == (below as Lang.Numeric)
        && (mid as Lang.Numeric) > 268.99 && (mid as Lang.Numeric) < 269.01;  // 140 + 129
}

(:test)
function layoutRingRightPastRingIsNull(logger as Test.Logger) as Lang.Boolean {
    return RidgelineLayout.ringRight(280, 140, 0, 30) == null
        && RidgelineLayout.ringRight(280, 140, 250, 269) == null    // dy == 129
        && RidgelineLayout.ringRight(280, 140, 250, 268) != null;
}

// A three-digit time such as 2:38 (time text ~156px wide, right edge 218)
// leaves the box where it always was: 6px past the digits, clear of them.
(:test)
function layoutSecondsNarrowTimeUnchanged(logger as Test.Logger) as Lang.Boolean {
    var b = RidgelineLayout.secondsBox(280, 140, 218, 126.0, 107, 29, 30);
    return b[0] == 224 && b[1] == 143 && b[2] == 29 && b[3] == 30 && b[4] == true;
}

// A four-digit time such as 10:08, 12:59 or any 24-hour time (~202px wide,
// right edge 241). The old clamp to w - 8 put the box at columns 243..271,
// whose right edge is in the ring's stroke (inner radius 132) on rows
// 151..172; now it ends at 263, inside the chord at 264.7.
// That is back over the digits, so the box is not clear of them and the
// seconds are not partially updated.
(:test)
function layoutSecondsWideTimeStaysInsideRing(logger as Test.Logger) as Lang.Boolean {
    var b = RidgelineLayout.secondsBox(280, 140, 241, 126.0, 107, 29, 30);
    return b[0] == 235 && b[1] == 143 && b[4] == false;
}

// For every right edge of the time text, the box ends inside the chord at its
// bottom edge, and is only marked clear when it starts 2px past the digits.
(:test)
function layoutSecondsNeverReachesRing(logger as Test.Logger) as Lang.Boolean {
    var limit = RidgelineLayout.ringRight(280, 140, 143, 173);
    if (limit == null) {
        return false;
    }
    for (var rightX = 140; rightX <= 270; rightX++) {
        var b = RidgelineLayout.secondsBox(280, 140, rightX, 126.0, 107, 29, 30);
        var x = b[0] as Lang.Number;
        var clear = b[4] as Lang.Boolean;
        if (x + 29 > (limit as Lang.Numeric)) {
            logger.error("rightX " + rightX + ": box ends at " + (x + 29));
            return false;
        }
        if (clear != (x >= rightX + 2)) {
            logger.error("rightX " + rightX + ": clearOfDigits is " + clear);
            return false;
        }
    }
    return true;
}

// A box whose rows leave the ring has nowhere safe to go: never clear.
(:test)
function layoutSecondsPastRingNotClear(logger as Test.Logger) as Lang.Boolean {
    var b = RidgelineLayout.secondsBox(280, 140, 150, 240.0, 107, 29, 30);
    return b[4] == false;
}
