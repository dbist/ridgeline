import Toybox.Lang;
import Toybox.Math;

// Placement maths for the time block, kept free of Dc so (:test) cases can
// call it directly with a device's font metrics.
module RidgelineLayout {

    const COLUMN_FULL = 0;
    const COLUMN_TEXT_ONLY = 1;
    const COLUMN_TRUNCATED = 2;
    const COLUMN_HIDDEN = 3;

    function columnTextFits(center as Lang.Numeric, width as Lang.Number,
            extraRight as Lang.Number, left as Lang.Numeric, right as Lang.Numeric) as Lang.Boolean {
        var halfWidth = Math.ceil(width / 2.0);
        return center - halfWidth >= left && center + halfWidth + extraRight <= right;
    }

    function columnValueFit(center as Lang.Numeric, width as Lang.Number,
            bolt as Lang.Number, markerWidth as Lang.Number,
            left as Lang.Numeric, right as Lang.Numeric) as Lang.Number {
        if (columnTextFits(center, width, bolt, left, right)) { return COLUMN_FULL; }
        if (columnTextFits(center, width, 0, left, right)) { return COLUMN_TEXT_ONLY; }
        if (columnTextFits(center, markerWidth, 0, left, right)) { return COLUMN_TRUNCATED; }
        return COLUMN_HIDDEN;
    }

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

    // Right edge of the AM/PM label. The clamp is the ring chord at the
    // label's top edge only (a zero-height span: the old inline maths never
    // looked at the glyph bottom), and it applies whether or not the goal
    // ring is drawn, because the round bezel clips at a similar radius.
    // Outside the ring, the label falls back to the screen edge (w - 8).
    function meridiemRight(w as Lang.Number, cy as Lang.Numeric,
            top as Lang.Numeric) as Lang.Numeric {
        var chord = ringRight(w, cy, top, top);
        if (chord == null) {
            return w - 8;
        }
        return chord as Lang.Numeric;
    }

    // Seconds sit in the lower right of the time block, bottom-aligned
    // against the digits, starting 6px right of the time text (rightX) and
    // kept inside the square screen (w - 8). Returns [x, top, width, height,
    // safe]; the box covers columns x..x+width-1 and rows
    // top..top+height-1, as Dc.setClip does.
    //
    // The safety flag applies to both full redraws and partial clears:
    // the box must clear the digits and any visible ring.
    function secondsBox(w as Lang.Number, cy as Lang.Numeric, rightX as Lang.Numeric,
            baseY as Lang.Numeric, timeH as Lang.Number, secsW as Lang.Number,
            secsH as Lang.Number, ringShown as Lang.Boolean)
            as Lang.Array<Lang.Number or Lang.Boolean> {
        var y   = baseY + (timeH / 2) - (secsH / 2) - 6;
        var top = (y - (secsH / 2)).toNumber();

        var limit = (w - 8) as Lang.Numeric;
        var visible = true;
        if (ringShown) {
            var chord = ringRight(w, cy, top, top + secsH);
            if (chord == null) {
                visible = false;
            } else if ((chord as Lang.Numeric) < limit) {
                limit = chord as Lang.Numeric;
            }
        }
        var x = rightX + 6;
        if (x + secsW > limit) { x = limit - secsW; }
        var left = x.toNumber();
        var safe = visible && left >= rightX + 2;

        return [ left, top, secsW, secsH, safe ]
            as Lang.Array<Lang.Number or Lang.Boolean>;
    }
}
