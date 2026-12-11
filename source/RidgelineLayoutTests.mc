import Toybox.Lang;
import Toybox.Test;

(:test)
function metricSlotReservesSpaceForBoltAndOddWidths(logger as Test.Logger) as Lang.Boolean {
    return RidgelineLayout.columnTextFits(0, 39, 5, -25, 25) &&
        !RidgelineLayout.columnTextFits(0, 41, 5, -25, 25) &&
        !RidgelineLayout.columnTextFits(0, 51, 0, -25, 25);
}

(:test)
function metricSlotRespectsBothSidesOfRing(logger as Test.Logger) as Lang.Boolean {
    return RidgelineLayout.columnTextFits(-60, 40, 0, -80, -35) &&
        !RidgelineLayout.columnTextFits(-60, 41, 0, -80, -35) &&
        !RidgelineLayout.columnTextFits(60, 37, 2, 35, 80);
}

(:test)
function metricOverflowPreservesContentThatFits(logger as Test.Logger) as Lang.Boolean {
    return RidgelineLayout.columnValueFit(50, 40, 9, 10, 25, 75) ==
            RidgelineLayout.COLUMN_TEXT_ONLY &&
        RidgelineLayout.columnValueFit(210, 40, 9, 10, 185, 240) ==
            RidgelineLayout.COLUMN_FULL &&
        RidgelineLayout.columnValueFit(140, 80, 0, 10, 110, 170) ==
            RidgelineLayout.COLUMN_TRUNCATED &&
        RidgelineLayout.columnValueFit(140, 80, 0, 10, 137, 144) ==
            RidgelineLayout.COLUMN_HIDDEN;
}

// Seconds box against the goal ring (issue #70), with the Enduro 3's
// metrics: 280x280, FONT_NUMBER_HOT 107px, FONT_TINY 30px, the time centred
// at cy - h*0.05 = 126. The box is then rows 143..172. The pair width of 29
// is estimated from screenshot.png, not measured. (:test) code is left out of
// normal builds; see CONTRIBUTING.md, "Running the unit tests".

// At the box's bottom edge (y 173, 33px below the centre) the ring's inner
// chord less margin ends at 140 + sqrt(129^2 - 33^2) = 264.7, well inside the
// screen-edge clamp of w - 8 = 272.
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

// A three-digit time such as 2:38 (time text ~156px wide, right edge 218):
// 6px past the digits and inside the ring, so safe for partial updates.
(:test)
function layoutSecondsNarrowTime(logger as Test.Logger) as Lang.Boolean {
    var b = RidgelineLayout.secondsBox(280, 140, 218, 126.0, 107, 29, 30, true);
    return (b[0] as Lang.Number) == 224 && (b[1] as Lang.Number) == 143
        && (b[2] as Lang.Number) == 29 && (b[3] as Lang.Number) == 30
        && (b[4] as Lang.Boolean) == true;
}

// A four-digit time such as 10:08, 12:59 or any 24-hour time (~202px wide,
// right edge 241). The ring pushes the box over the time, so it is not safe to draw.
// Without the ring, the original placement clears the digits.
(:test)
function layoutSecondsWideTimeRingOnVsOff(logger as Test.Logger) as Lang.Boolean {
    var on  = RidgelineLayout.secondsBox(280, 140, 241, 126.0, 107, 29, 30, true);
    var off = RidgelineLayout.secondsBox(280, 140, 241, 126.0, 107, 29, 30, false);
    return (on[0] as Lang.Number) == 235 && (on[1] as Lang.Number) == 143
        && (on[4] as Lang.Boolean) == false
        && (off[0] as Lang.Number) == 243 && (off[1] as Lang.Number) == 143
        && (off[4] as Lang.Boolean) == true;
}

// With the ring shown the box ends at x + 29 - 1, inside the chord at 264.7,
// up to a right edge of 233 for the time text.
(:test)
function layoutSecondsRingThreshold(logger as Test.Logger) as Lang.Boolean {
    var last  = RidgelineLayout.secondsBox(280, 140, 233, 126.0, 107, 29, 30, true);
    var first = RidgelineLayout.secondsBox(280, 140, 234, 126.0, 107, 29, 30, true);
    return (last[0] as Lang.Number) == 235 && (last[4] as Lang.Boolean) == true
        && (first[0] as Lang.Number) == 235 && (first[4] as Lang.Boolean) == false;
}

// Sweep the time edges: a safe placement must clear both boundaries.
(:test)
function layoutSecondsSafeNeverReachesRing(logger as Test.Logger) as Lang.Boolean {
    var limit = RidgelineLayout.ringRight(280, 140, 143, 173);
    if (limit == null) {
        return false;
    }
    for (var rightX = 140; rightX <= 270; rightX++) {
        var on  = RidgelineLayout.secondsBox(280, 140, rightX, 126.0, 107, 29, 30, true);
        var off = RidgelineLayout.secondsBox(280, 140, rightX, 126.0, 107, 29, 30, false);
        var x = on[0] as Lang.Number;
        var want = rightX + 6;
        if (want > 280 - 8 - 29) {
            want = 280 - 8 - 29;
        }
        if ((off[0] as Lang.Number) != want) {
            logger.error("rightX " + rightX + ": box at " + x + ", want " + want);
            return false;
        }
        var clear = x >= rightX + 2;
        var inside = x + 29 <= (limit as Lang.Numeric);
        if ((on[4] as Lang.Boolean) != (clear && inside)) {
            logger.error("rightX " + rightX + ": ring on, safe is " + on[4]);
            return false;
        }
        if ((off[4] as Lang.Boolean) != (want >= rightX + 2)) {
            logger.error("rightX " + rightX + ": ring off, safe is " + off[4]);
            return false;
        }
    }
    return true;
}

// A box whose rows leave the ring has nowhere safe to go while the ring is
// shown; with it off, only the digits matter.
(:test)
function layoutSecondsPastRing(logger as Test.Logger) as Lang.Boolean {
    var on  = RidgelineLayout.secondsBox(280, 140, 150, 240.0, 107, 29, 30, true);
    var off = RidgelineLayout.secondsBox(280, 140, 150, 240.0, 107, 29, 30, false);
    return (on[4] as Lang.Boolean) == false && (off[4] as Lang.Boolean) == true;
}

// Same wide time as the ring-on/off case: a smaller font can clear both.
(:test)
function layoutSecondsSmallerBoxCanFit(logger as Test.Logger) as Lang.Boolean {
    var b = RidgelineLayout.secondsBox(280, 140, 241, 126.0, 107, 21, 22, true);
    return (b[0] as Lang.Number) == 243 && (b[4] as Lang.Boolean);
}
