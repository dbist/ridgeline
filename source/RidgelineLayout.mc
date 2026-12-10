import Toybox.Lang;
import Toybox.Math;

// Placement maths for the time block, kept free of Dc so (:test) cases can
// call it directly with a device's font metrics.
module RidgelineLayout {

    // Furthest x right of the centre that stays inside the goal ring on every
    // row from top to bottom, or null if a row is past the ring's top or
    // bottom. The ring (radius w/2 - 5, pen 6) has its inner edge at
    // w/2 - 8; 3px more is margin, as for the AM/PM label. The chord is
    // narrowest at the row furthest from cy, so that row sets the limit.
    function ringRight(w as Lang.Number, cy as Lang.Numeric, top as Lang.Numeric,
            bottom as Lang.Numeric) as Lang.Numeric or Null {
        var inner = (w / 2) - 5 - 3 - 3;
        var dy = (top - cy).abs();
        var db = (bottom - cy).abs();
        if (db > dy) {
            dy = db;
        }
        if (dy >= inner) {
            return null;
        }
        return (w / 2) + Math.sqrt((inner * inner) - (dy * dy));
    }

    // Seconds sit in the lower right of the time block, bottom-aligned
    // against the digits, starting 6px right of the time text (rightX) and
    // kept inside the square screen (w - 8). Returns [x, top, width, height,
    // partialSafe]; the box covers columns x..x+width-1 and rows
    // top..top+height-1, as Dc.setClip does.
    //
    // The box is placed the same whether or not onPartialUpdate may use it,
    // so seconds drawn on a full redraw never move. partialSafe says whether
    // onPartialUpdate may clear the box to black every second: only if it
    // starts at least 2px right of the digits and, while the goal ring is
    // shown, ends inside the ring's inner chord over all its rows. A wide
    // time can push the box into the ring (issue #70), where that clear
    // would wipe the ring; such a box is not partialSafe.
    function secondsBox(w as Lang.Number, cy as Lang.Numeric, rightX as Lang.Numeric,
            baseY as Lang.Numeric, timeH as Lang.Number, secsW as Lang.Number,
            secsH as Lang.Number, ringShown as Lang.Boolean)
            as Lang.Array<Lang.Number or Lang.Boolean> {
        var y   = baseY + (timeH / 2) - (secsH / 2) - 6;
        var top = (y - (secsH / 2)).toNumber();

        var x = rightX + 6;
        if (x + secsW > w - 8) {
            x = w - 8 - secsW;
        }
        // x is positive in any real layout, so toNumber() floors, and the
        // tests below use the box as placed.
        var left = x.toNumber();

        var safe = left >= rightX + 2;
        if (safe && ringShown) {
            // Bottom edge as top + secsH, a row past the box: one pixel safe.
            // No chord (rows past the ring) means no safe place.
            var right = ringRight(w, cy, top, top + secsH);
            safe = false;
            if (right != null) {
                safe = (left + secsW) <= (right as Lang.Numeric);
            }
        }

        return [ left, top, secsW, secsH, safe ]
            as Lang.Array<Lang.Number or Lang.Boolean>;
    }
}
