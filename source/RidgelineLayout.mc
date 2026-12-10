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
    // against the digits, starting 6px right of the time text (rightX).
    // Returns [x, top, width, height, clearOfDigits]; the box covers columns
    // x..x+width-1 and rows top..top+height-1, as Dc.setClip does.
    //
    // A wide time would push the box into the goal ring, where
    // onPartialUpdate's clear wipes the ring to black every second (issue
    // #70), so the box's right edge is clamped to ringRight over its rows.
    // The clamp can push it back over the digits; clearOfDigits is then
    // false, and so it is whenever the box cannot sit inside the ring.
    // When true, the box is at least 2px right of rightX and inside the ring.
    function secondsBox(w as Lang.Number, cy as Lang.Numeric, rightX as Lang.Numeric,
            baseY as Lang.Numeric, timeH as Lang.Number, secsW as Lang.Number,
            secsH as Lang.Number) as Lang.Array<Lang.Number or Lang.Boolean> {
        var y   = baseY + (timeH / 2) - (secsH / 2) - 6;
        var top = (y - (secsH / 2)).toNumber();

        // Bottom edge as top + secsH, a row past the box: one pixel safe.
        var right = ringRight(w, cy, top, top + secsH);
        var limit = (w - 8) as Lang.Numeric;
        if (right != null) {
            limit = right;
        }

        var x = rightX + 6;
        if (x + secsW > limit) {
            x = limit - secsW;
        }
        // x is positive in any real layout (it is at least w/2 - secsW), so
        // toNumber() floors: the box only moves left, away from the ring,
        // and the digits test below uses the box as placed.
        var left = x.toNumber();

        return [ left, top, secsW, secsH,
                 (right != null) && (left >= rightX + 2) ]
            as Lang.Array<Lang.Number or Lang.Boolean>;
    }
}
