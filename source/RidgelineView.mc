import Toybox.WatchUi;
import Toybox.Graphics;
import Toybox.System;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.ActivityMonitor;
import Toybox.Activity;
import Toybox.Application;
import Toybox.Complications;

// Shared by the draw code and the status hold-geometry tests.
module RidgelineStatusLayout {
    const DATE_Y = 0.20;
    const ROW_Y = 0.115;
    const STATUS_GAP = 14; // centre-to-centre icon spacing

    function holdBounds(h as Number, dateFontH as Number, firstX as Number,
            lastX as Number) as Array<Numeric> {
        // Pad the outer icons by one pitch; a lone dot gets at least three
        // pitches of width overall.
        var pad = (firstX == lastX) ? STATUS_GAP * 1.5 : STATUS_GAP;
        var y = h * ROW_Y;
        var dateTop = (h * DATE_Y) - (dateFontH / 2.0);
        // Hit-test edges are inclusive, so leave the date's first pixel out.
        var lastY = dateTop.toNumber() - 1;
        var bottom = y + STATUS_GAP;
        return [firstX - pad, y - STATUS_GAP, lastX + pad,
            (bottom < lastY) ? bottom : lastY] as Array<Numeric>;
    }
}

class RidgelineView extends WatchUi.WatchFace {

    hidden const LABEL_COLOR = 0x555555;
    // The MIP palette has four levels per channel (00/55/AA/FF), so there is
    // no grey between black and 0x555555; the track is set apart by width.
    hidden const DIM_COLOR   = 0x555555;
    hidden const LABEL_COLOR_BRIGHT = 0xAAAAAA;
    hidden const CHARGING_COLOR = 0x55FF55;
    hidden const DISCONNECTED_COLOR = 0xFF0000;

    // Goal-ring colours for each multiple of the goal past the first: light
    // green, blue, purple, then repeat. All are in the 64-colour MIP palette.
    hidden const LAP_COLORS  = [0x55FF55, 0x00AAFF, 0xAA55FF] as Array<Number>;

    // Move bar (issue #39): red like the native one, at most five 6-degree
    // segments 2 degrees apart, centred on 6 o'clock (251..289 degrees).
    // Any wider and the arc rises into the outer metric labels.
    hidden const MOVE_BAR_COLOR = 0xFF0000;
    hidden const MOVE_BAR_START = 251;
    hidden const MOVE_BAR_SEG   = 6;
    hidden const MOVE_BAR_STEP  = 8;

    hidden var mLowPower as Boolean = false;

    // mSecsBox (a secondsBox result) is null when a partial redraw must not
    // run; mPartialOk stays false once the power budget is exceeded.
    hidden var mSecsBox   as Array<Number or Boolean> or Null = null;
    hidden var mPartialOk as Boolean = true;
    hidden var mSecsW     as Array<Number> or Null = null;
    hidden var mSecsFont as Graphics.FontType = Graphics.FONT_TINY;
    hidden var mAccent    as Number = 0xFF5500;
    hidden var mShowSecs  as Boolean = true;
    hidden var mSaveSecondsPower as Boolean = false;
    hidden var mDateFormat as Number = RidgelineDateFormat.DEFAULT;
    hidden var mShowRing  as Boolean = true;
    hidden var mShowStatus as Boolean = true;
    hidden var mRingSource as Number = RidgelineRing.STEPS;
    hidden var mShowMoveBar as Boolean = true;
    hidden var mLapColors as Array<Number> = LAP_COLORS;
    hidden var mColumns as Lang.Array<Lang.Number> = RidgelineMetrics.COLUMN_DEFAULTS;
    // Hold targets for the metric columns and status row, from the last onUpdate:
    // [[left, top, right, bottom, complicationType or null], ...].
    hidden var mHitBoxes as Lang.Array = [];

    // Fixed per screen, from onLayout.
    hidden var mW as Number = 0;
    hidden var mH as Number = 0;
    hidden var mCx as Number = 0;
    hidden var mCy as Number = 0;
    hidden var mThaiH  as Number = 0;    // FONT_NUMBER_THAI_HOT
    hidden var mHotH   as Number = 0;    // FONT_NUMBER_HOT
    hidden var mTinyH  as Number = 0;    // FONT_TINY
    hidden var mXtinyH as Number = 0;    // FONT_XTINY
    hidden var mValueY as Float = 0.0;   // metric value row
    hidden var mLabelY as Float = 0.0;   // metric label row

    // Rebuilt when the minute, the local day or the 12/24-hour setting
    // changes (layoutMinute). The day is part of the key because
    // minute-of-day repeats: a clock set forward by whole days would keep the
    // old date.
    hidden var mMinuteKey  as Number = -1;
    hidden var mDayKey     as Number = -1;
    hidden var mIs24Key    as Boolean or Null = null;
    hidden var mDateText   as String = "";
    hidden var mTimeText   as String = "";
    hidden var mTimeFont   as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    hidden var mTimeBaseY  as Float = 0.0;
    hidden var mMerText    as String or Null = null;  // "AM"/"PM", or null in 24-hour mode
    hidden var mMerX       as Numeric = 0.0;
    hidden var mMerY       as Numeric = 0.0;
    // secondsBox() for the current time text.
    hidden var mSecsLayout as Array<Number or Boolean> or Null = null;

    function initialize() {
        WatchFace.initialize();
        loadSettings();
    }

    function onLayout(dc as Dc) as Void {
        mW  = dc.getWidth();
        mH  = dc.getHeight();
        mCx = mW / 2;
        mCy = mH / 2;
        mThaiH  = dc.getFontHeight(Graphics.FONT_NUMBER_THAI_HOT);
        mHotH   = dc.getFontHeight(Graphics.FONT_NUMBER_HOT);
        mTinyH  = dc.getFontHeight(Graphics.FONT_TINY);
        mXtinyH = dc.getFontHeight(Graphics.FONT_XTINY);

        // Stack the label under the value using the real font boxes rather
        // than a second magic fraction. FONT_TINY and FONT_XTINY differ per
        // device, and the old h*0.822 left the two rows touching at 280px.
        mValueY = mH * 0.730;
        mLabelY = mValueY + (mTinyH / 2) + (mXtinyH / 2) + 3;

        mSecsW = null;
        mMinuteKey = -1;
    }

    function loadSettings() as Void {
        mAccent   = ridgelineAccentColor();
        mShowSecs = getSetting("ShowSeconds", true) as Boolean;
        mSaveSecondsPower = getSetting("SaveSecondsPower", false) as Boolean;
        mDateFormat = ridgelineDateFormat();
        mShowRing = getSetting("ShowGoalRing", true) as Boolean;
        mShowStatus = getSetting("ShowStatusIcons", true) as Boolean;
        mShowMoveBar = getSetting("ShowMoveBar", true) as Boolean;
        // Validated the same way as the settings menu, so the menu names
        // what is on screen (issue #64).
        mRingSource = ridgelineRingSource();
        mMinuteKey = -1;
        mSecsBox = null;
        mColumns = [] as Array<Number>;
        for (var i = 0; i < RidgelineMetrics.COLUMN_KEYS.size(); i++) {
            mColumns.add(ridgelineColumnMetric(i));
        }

        // Drop a lap colour that matches the accent, or the first lap past the
        // goal would look identical to the progress towards it.
        mLapColors = [] as Array<Number>;
        for (var i = 0; i < LAP_COLORS.size(); i++) {
            if (LAP_COLORS[i] != mAccent) {
                mLapColors.add(LAP_COLORS[i]);
            }
        }
    }

    // Type-checked like every other read: see ridgelineGetProperty.
    hidden function getSetting(key as String,
            fallback as Properties.ValueType) as Properties.ValueType {
        return ridgelineGetProperty(key, fallback);
    }

    // ---------------------------------------------------------------- draw

    function onUpdate(dc as Dc) as Void {
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }

        // onPartialUpdate leaves its clip set (clearing it there would charge
        // each tick as a full-screen redraw), so reset it for the full draw.
        if (dc has :clearClip) {
            dc.clearClip();
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        // One read of each per frame, passed down. Reading the clock once
        // also means the time and the seconds always come from the same
        // instant, so a frame can't show the old minute with :00.
        var clock    = System.getClockTime();
        var settings = System.getDeviceSettings();
        var info     = ActivityMonitor.getInfo();
        var stats    = System.getSystemStats();

        var minuteKey = (clock.hour * 60) + clock.min;
        var dayKey    = Time.today().value();
        if (minuteKey != mMinuteKey || dayKey != mDayKey ||
            settings.is24Hour != mIs24Key) {
            layoutMinute(dc, clock, settings.is24Hour);
            mMinuteKey = minuteKey;
            mDayKey    = dayKey;
            mIs24Key   = settings.is24Hour;
        }

        if (mShowRing) {
            var p = ringProgress(info, stats);
            drawRing(dc, p[0], p[1],
                mRingSource == RidgelineRing.BATTERY && RidgelineMetrics.isLowBattery(stats.battery));
        }
        if (mShowMoveBar) {
            drawMoveBar(dc, info);
        }

        drawDate(dc);
        drawTime(dc);
        mSecsBox = null;
        if (ridgelineSecondsVisible(mShowSecs, mSaveSecondsPower,
                settings.doNotDisturb == true, RidgelineMetrics.isLowBattery(stats.battery))) {
            var box = mSecsLayout as Lang.Array<Lang.Number or Lang.Boolean>;
            // With the wrist down, seconds only stay if onPartialUpdate can
            // keep them current. Both power modes need a box clear of the
            // digits and any visible goal ring.
            var refreshable = canPartialUpdate() && (box[4] as Boolean);
            if ((box[4] as Boolean) && (!mLowPower || refreshable)) {
                drawSeconds(dc, box, clock.sec);
            }
            if (refreshable) {
                mSecsBox = box;
            }
        }
        // Metrics rebuilds the hold targets before the status row can append one.
        drawMetrics(dc, info, stats, settings);
        drawStatusRow(dc, settings);
    }

    // Everything that changes at most once a minute: date and time text, the
    // time font and where the AM/PM label and the seconds go beside it.
    hidden function layoutMinute(dc as Dc, clock as System.ClockTime, is24Hour as Lang.Boolean) as Void {
        var now = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        mDateText = RidgelineDateFormat.formatDate(mDateFormat,
            now.day_of_week as String, now.day, now.month as String);

        var hour = clock.hour;
        if (!is24Hour) {
            hour = hour % 12;
            if (hour == 0) { hour = 12; }
        }
        mTimeText = Lang.format("$1$:$2$", [
            is24Hour ? hour.format("%02d") : hour.format("%d"),
            clock.min.format("%02d")
        ]);

        mTimeFont = Graphics.FONT_NUMBER_THAI_HOT;
        var fontH = mThaiH;
        if (fontH > (mH * 0.40) ||
            dc.getTextWidthInPixels(mTimeText, mTimeFont) > (mW * 0.88)) {
            mTimeFont = Graphics.FONT_NUMBER_HOT;
            fontH = mHotH;
        }

        mTimeBaseY = mCy - (mH * 0.05);
        var textW  = dc.getTextWidthInPixels(mTimeText, mTimeFont);
        var rightX = mCx + (textW / 2);

        mMerText = null;
        if (!is24Hour) {
            layoutMeridiem(dc, clock.hour, rightX, mTimeBaseY, fontH);
        }
        mSecsLayout = secondsBox(dc, rightX, mTimeBaseY, fontH);
    }

    // [value, goal] for the goal ring's source (RingSource, issue #40).
    hidden function ringProgress(info as ActivityMonitor.Info,
            stats as System.Stats) as Array<Number> {
        if (mRingSource == RidgelineRing.FLOORS) {
            if (!(info has :floorsClimbed)) {
                return [0, 0];
            }
            return RidgelineRing.progress(info.floorsClimbed,
                RidgelineRing.goalOr(info.floorsClimbedGoal, RidgelineRing.FLOORS_GOAL));
        }
        if (mRingSource == RidgelineRing.INTENSITY) {
            if (!(info has :activeMinutesWeek)) {
                return [0, 0];
            }
            var week = info.activeMinutesWeek;
            return RidgelineRing.progress((week == null) ? null : week.total,
                RidgelineRing.goalOr(info.activeMinutesWeekGoal, RidgelineRing.INTENSITY_GOAL));
        }
        if (mRingSource == RidgelineRing.BATTERY) {
            return RidgelineRing.progress(stats.battery, 100);
        }
        return RidgelineRing.progress(info.steps,
            RidgelineRing.goalOr(info.stepGoal, RidgelineRing.STEP_GOAL));
    }

    hidden function drawRing(dc as Dc, value as Number, goal as Number,
            lowBattery as Boolean) as Void {
        var cx      = mCx;
        var cy      = mCy;
        var radius  = (mW / 2) - 5;

        dc.setPenWidth(2);
        var trackColor = (lowBattery && value == 0) ? RidgelineMetrics.LOW_BATTERY : DIM_COLOR;
        dc.setColor(trackColor, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, radius);
        dc.setPenWidth(6);

        // A completed lap stays as a full circle in its own colour; the next
        // lap sweeps over it.
        var seg   = RidgelineRing.segments(value, goal);
        var lap   = seg[0];
        var sweep = seg[1];

        if (lap > 0) {
            dc.setColor(ringColor(lap - 1), Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(cx, cy, radius);
        }

        if (sweep < 1) {
            return;
        }

        // 90 degrees is 12 o'clock; sweep clockwise.
        var color = (lap == 0 && lowBattery) ? RidgelineMetrics.LOW_BATTERY : ringColor(lap);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, radius, Graphics.ARC_CLOCKWISE, 90, RidgelineRing.endAngle(sweep));
    }

    // One segment per move-bar level, filled left to right, just inside the
    // goal ring (radius w/2 - 5, pen 6) with a visible gap. Drawn in the
    // same place whether or not the ring is on.
    hidden function drawMoveBar(dc as Dc, info as ActivityMonitor.Info) as Void {
        if (!(info has :moveBarLevel)) {
            return;
        }
        var level = info.moveBarLevel;
        if (level == null || level <= ActivityMonitor.MOVE_BAR_LEVEL_MIN) {
            return;
        }
        if (level > ActivityMonitor.MOVE_BAR_LEVEL_MAX) {
            level = ActivityMonitor.MOVE_BAR_LEVEL_MAX;
        }
        var radius = (mW / 2) - 5 - 9;
        dc.setPenWidth(3);
        dc.setColor(MOVE_BAR_COLOR, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < level; i++) {
            var start = MOVE_BAR_START + (i * MOVE_BAR_STEP);
            dc.drawArc(mCx, mCy, radius, Graphics.ARC_COUNTER_CLOCKWISE,
                start, start + MOVE_BAR_SEG);
        }
    }

    // Lap 0 (working towards the goal) is the accent; every lap past the goal
    // cycles through mLapColors.
    hidden function ringColor(lap as Number) as Number {
        if (lap == 0) {
            return mAccent;
        }
        return mLapColors[(lap - 1) % mLapColors.size()];
    }

    hidden function drawDate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(mCx, mH * RidgelineStatusLayout.DATE_Y, Graphics.FONT_SMALL, mDateText,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    hidden function drawTime(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(mCx, mTimeBaseY, mTimeFont, mTimeText,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        if (mMerText != null) {
            dc.setColor(LABEL_COLOR_BRIGHT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(mMerX, mMerY, Graphics.FONT_XTINY, mMerText,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // AM/PM sits in the upper right of the time block, mirroring the seconds
    // in the lower right, so 7:00 reads differently morning and evening. It
    // is drawn with the time, so it stays visible in low-power mode.
    hidden function layoutMeridiem(dc as Dc, hour24 as Number, rightX as Numeric,
            baseY as Numeric, timeH as Number) as Void {
        var w     = mW;
        var text  = (hour24 < 12) ? "AM" : "PM";
        var font  = Graphics.FONT_XTINY;
        var textW = dc.getTextWidthInPixels(text, font);
        var textH = mXtinyH;

        // Number fonts carry empty space above the digits. Dropping by 0.13
        // of the time font's height puts the label on the top of the glyphs
        // instead of the box (14px of FONT_NUMBER_HOT's 107px on the Enduro 3).
        var y = baseY - (timeH / 2) + (textH / 2) + (timeH * 0.13);

        // Keep the label inside the goal ring, not just the square screen:
        // at this height the ring is well inside w - 8, and "PM" after 12:59
        // ran across it. Clamp to the ring's chord at the label's top edge
        // (the edge furthest from the centre, so the narrowest), measured
        // from the ring's inner edge (radius w/2 - 5, pen 6) less a margin.
        var inner = (w / 2) - 5 - 3 - 3;
        var dy    = (y - (textH / 2)) - mCy;
        var limit = (inner > dy.abs())
            ? (w / 2) + Math.sqrt((inner * inner) - (dy * dy))
            : w - 8;

        var x = rightX + 6;
        if (x + textW > limit) {
            x = limit - textW;
        }

        mMerText = text;
        mMerX    = x;
        mMerY    = y;
    }

    // Keep a stable box for every possible second. Try a smaller font if
    // the standard one touches the time or ring; if neither fits, omit it.
    hidden function secondsBox(dc as Dc, rightX as Numeric, baseY as Numeric,
            timeH as Number) as Array<Number or Boolean> {
        if (mSecsW == null) {
            mSecsW = [measureSeconds(dc, Graphics.FONT_TINY),
                measureSeconds(dc, Graphics.FONT_XTINY)];
        }
        var widths = mSecsW as Array<Number>;
        mSecsFont = Graphics.FONT_TINY;
        var box = RidgelineLayout.secondsBox(mW, mCy, rightX, baseY, timeH,
            widths[0], mTinyH, mShowRing);
        if (box[4] as Boolean) {
            return box;
        }
        mSecsFont = Graphics.FONT_XTINY;
        return RidgelineLayout.secondsBox(mW, mCy, rightX, baseY, timeH,
            widths[1], mXtinyH, mShowRing);
    }

    hidden function measureSeconds(dc as Dc, font as Graphics.FontType) as Number {
        var widest = 0;
        for (var sec = 0; sec < 60; sec++) {
            var width = dc.getTextWidthInPixels(sec.format("%02d"), font);
            if (width > widest) { widest = width; }
        }
        return widest + 1; // room for antialiasing
    }

    hidden function drawSeconds(dc as Dc, box as Lang.Array<Lang.Number or Lang.Boolean>,
            sec as Lang.Number) as Void {
        var secs = sec.format("%02d");
        dc.setColor(mAccent, Graphics.COLOR_TRANSPARENT);
        dc.drawText(box[0] as Number, (box[1] as Number) + ((box[3] as Number) / 2),
            mSecsFont, secs,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    hidden function canPartialUpdate() as Boolean {
        return mPartialOk && (WatchUi.WatchFace has :onPartialUpdate);
    }

    function onPartialUpdate(dc as Dc) as Void {
        if (!mShowSecs || mSecsBox == null || !mPartialOk) {
            return;
        }
        var box = mSecsBox as Lang.Array<Lang.Number or Lang.Boolean>;
        dc.setClip(box[0] as Number, box[1] as Number, box[2] as Number, box[3] as Number);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        drawSeconds(dc, box, System.getClockTime().sec);
    }

    // No Dc here, so the seconds already on screen stay until the next full
    // redraw (at most a minute); requestUpdate asks for it sooner.
    function onPartialBudgetExceeded() as Void {
        mPartialOk = false;
        mSecsBox = null;
        WatchUi.requestUpdate();
    }

    hidden function drawMetrics(dc as Dc, info as ActivityMonitor.Info,
            stats as System.Stats, settings as System.DeviceSettings) as Void {
        var w = mW;
        var h = mH;
        var valueFont = Graphics.FONT_TINY as Graphics.FontType;
        var labelFont = Graphics.FONT_XTINY as Graphics.FontType;
        var valueY = mValueY;
        var labelY = mLabelY;

        // Outer columns sit at 0.26/0.74, not 0.23/0.77: this row is low
        // enough that the round bezel clips text pushed further out.
        var xs = [w * 0.26, w * 0.50, w * 0.74];

        // While charging, the battery column's value carries a bolt after
        // it. Index 4 flags that, so placement keeps the bolt inside the ring
        // and clear of the next column; the text itself stays centred.
        var charging = (stats has :charging) && (stats.charging == true);
        var cols = [] as Array<Array>;
        for (var i = 0; i < xs.size(); i++) {
            var m = RidgelineMetrics.read(mColumns[i], info, stats, settings);
            m.add(charging && mColumns[i] == RidgelineMetrics.BATTERY);
            cols.add(m);
        }

        // Try full values, compact values, then compact values in the label font.
        var passes = [[0, valueFont], [3, valueFont], [3, labelFont]];
        var places = null;
        var font   = valueFont;
        for (var k = 0; k < passes.size() && places == null; k++) {
            var pass = passes[k] as Lang.Array;
            font = pass[1] as Graphics.FontType;
            places = placeColumns(dc, cols, xs, w, h, valueY, labelY,
                pass[0] as Lang.Number, font, labelFont);
        }
        if (places == null) {
            places = fitOverflowColumns(dc, cols, xs, font, labelFont);
        }

        // Hold targets span the value and label lines. Neighbouring boxes
        // meet at the midpoint between the columns as placed, so they never
        // overlap even after placeColumns moves an outer column inward. The
        // outer edges reach half the default column pitch (0.24w) outward.
        var top    = valueY - (metricFontH(font) / 2);
        var bottom = labelY + (mXtinyH / 2);
        var halfW  = (w * 0.24) / 2;
        var last   = cols.size() - 1;
        var centers = [] as Array<Numeric>;
        for (var i = 0; i <= last; i++) {
            centers.add(((places as Lang.Array)[i] as Lang.Array)[0] as Numeric);
        }
        mHitBoxes = [];

        for (var i = 0; i <= last; i++) {
            var m = cols[i];
            var p = (places as Lang.Array)[i] as Lang.Array;
            var x = p[0] as Numeric;
            drawColumn(dc, x, valueY, labelY, p[1] as String, p[2] as String,
                m[2] as Number, font, labelFont);
            if (p[3] == true) {
                var textW = dc.getTextWidthInPixels(p[1] as Lang.String, font);
                var fontH = metricFontH(font);
                drawChargingBolt(dc, x + (textW / 2) + (fontH * 0.1), valueY, fontH);
            }
            var boxL = (i == 0)    ? centers[i] - halfW : (centers[i - 1] + centers[i]) / 2;
            var boxR = (i == last) ? centers[i] + halfW : (centers[i] + centers[i + 1]) / 2;
            mHitBoxes.add([boxL, top, boxR, bottom,
                RidgelineMetrics.complicationType(mColumns[i], m[1] as Lang.String)]);
        }
    }

    // The metric rows only use FONT_TINY (values) and FONT_XTINY (labels, and
    // values in the last placement pass).
    hidden function metricFontH(font as Graphics.FontType) as Lang.Number {
        return (font == Graphics.FONT_TINY) ? mTinyH : mXtinyH;
    }

    // Gap plus bolt, as drawn by drawChargingBolt for a font this tall.
    hidden function boltWidth(fontH as Number) as Lang.Number {
        return ((fontH * 0.1) + (fontH * 9 / 30.0)).toNumber() + 1;
    }

    // Vertices are in units of fontH / 30, so the bolt scales with the font.
    hidden function drawChargingBolt(dc as Dc, x as Numeric, y as Numeric,
            fontH as Number) as Void {
        var k = fontH / 30.0;
        var shape = [[5, -8], [0, 1], [4, 1], [3, 8], [9, -1], [5, -1]] as Array<Array<Number>>;
        var pts = [] as Array<Graphics.Point2D>;
        for (var i = 0; i < shape.size(); i++) {
            var v = shape[i];
            pts.add([
                (x + (v[0] * k)).toNumber(),
                (y + (v[1] * k)).toNumber()
            ] as Graphics.Point2D);
        }
        dc.setColor(CHARGING_COLOR, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(pts);
    }

    // The complication for the hold target at (x, y), or null.
    function complicationAt(x as Number, y as Number) as Complications.Type or Null {
        for (var i = 0; i < mHitBoxes.size(); i++) {
            var b = mHitBoxes[i] as Lang.Array;
            if (x >= (b[0] as Numeric) && x <= (b[2] as Numeric) &&
                y >= (b[1] as Numeric) && y <= (b[3] as Numeric)) {
                return b[4] as Complications.Type or Null;
            }
        }
        return null;
    }

    // Half-width of the area inside the goal ring (inner edge less a margin)
    // at height y; text lines are tested at their baseline, where the glyphs
    // end, rather than their centre.
    hidden function ringHalfWidth(w as Number, h as Number, y as Numeric) as Numeric {
        var inner = (w / 2) - 5 - 3 - 4;
        var dy = (y - (h / 2)).abs();
        return (inner > dy) ? Math.sqrt((inner * inner) - (dy * dy)) : 0;
    }

    // Positions each column using value text index textIdx (0 full, 3
    // compact) of a RidgelineMetrics.read() result. An outer column moves
    // inward until both its value and its label fit inside the ring. Returns
    // [x, value, label, showBolt] per column, or null on a collision.
    hidden function placeColumns(dc as Dc, cols as Array<Array>, xs as Array<Float>,
            w as Number, h as Number, valueY as Float, labelY as Float,
            textIdx as Lang.Number, valueFont as Graphics.FontType,
            labelFont as Graphics.FontType) as Array or Null {
        var valueBase = valueY + (metricFontH(valueFont) / 2)
            - Graphics.getFontDescent(valueFont);
        var labelBase = labelY + (mXtinyH / 2)
            - Graphics.getFontDescent(labelFont);
        var valueHalf = ringHalfWidth(w, h, valueBase);
        var labelHalf = ringHalfWidth(w, h, labelBase);
        var cx  = w / 2;
        var gap = dc.getTextWidthInPixels(" ", labelFont);
        var last = cols.size() - 1;

        var places = [];
        var prevRight = null as Numeric or Null;
        for (var i = 0; i <= last; i++) {
            var m    = cols[i];
            var text = (textIdx < 0) ? "" : (m[textIdx] as Lang.String);
            var valW = dc.getTextWidthInPixels(text, valueFont);
            var label = m[1] as Lang.String;
            var lblW = dc.getTextWidthInPixels(label, labelFont);
            var colW = (lblW > valW) ? lblW : valW;
            // Extent left and right of x; a charging bolt only adds on the right.
            var bolt   = (textIdx >= 0 && m[4] == true) ? boltWidth(metricFontH(valueFont)) : 0;
            var leftE  = Math.ceil(colW / 2.0);
            var rightE = Math.ceil(valW / 2.0) + bolt;
            if (leftE > rightE) { rightE = leftE; }

            var x = xs[i] as Numeric;
            if (i == 0) {
                var minX = cx - valueHalf + Math.ceil(valW / 2.0);
                var minL = cx - labelHalf + Math.ceil(lblW / 2.0);
                if (minL > minX) { minX = minL; }
                if (x < minX) { x = minX; }
            } else if (i == last) {
                var maxX = cx + valueHalf - Math.ceil(valW / 2.0) - bolt;
                var maxL = cx + labelHalf - Math.ceil(lblW / 2.0);
                if (maxL < maxX) { maxX = maxL; }
                if (x > maxX) { x = maxX; }
            }

            if (!RidgelineLayout.columnTextFits(x, valW, bolt, cx - valueHalf, cx + valueHalf) ||
                    !RidgelineLayout.columnTextFits(x, lblW, 0, cx - labelHalf, cx + labelHalf) ||
                    (prevRight != null && x - leftE < prevRight + gap)) {
                return null;
            }
            prevRight = x + rightE;
            places.add([x, text, label, bolt > 0]);
        }
        return places;
    }

    hidden function fitOverflowColumns(dc as Dc, cols as Array<Array>, xs as Array<Float>,
            font as Graphics.FontType, labelFont as Graphics.FontType) as Array {
        var labels = placeColumns(dc, cols, xs, mW, mH, mValueY, mLabelY, -1, font, labelFont);
        var centers = [] as Array<Numeric>;
        var last = cols.size() - 1;
        for (var i = 0; i <= last; i++) {
            centers.add((labels == null) ? xs[i] : ((labels[i] as Array)[0] as Numeric));
        }

        var baseline = mValueY + (metricFontH(font) / 2) - Graphics.getFontDescent(font);
        var halfWidth = ringHalfWidth(mW, mH, baseline);
        var ringLeft = mCx - halfWidth;
        var ringRight = mCx + halfWidth;
        var pad = (dc.getTextWidthInPixels(" ", labelFont) / 2.0) + 1;
        var places = [];
        for (var i = 0; i <= last; i++) {
            var center = centers[i];
            var left = (i == 0) ? ringLeft : (centers[i - 1] + center) / 2.0 + pad;
            var right = (i == last) ? ringRight : (center + centers[i + 1]) / 2.0 - pad;
            if (left < ringLeft) { left = ringLeft; }
            if (right > ringRight) { right = ringRight; }
            var metric = cols[i];
            var text = metric[3] as String;
            var width = dc.getTextWidthInPixels(text, font);
            var bolt = (metric[4] == true) ? boltWidth(metricFontH(font)) : 0;
            var fit = RidgelineLayout.columnValueFit(center, width, bolt,
                dc.getTextWidthInPixels("...", font), left, right);
            if (fit == RidgelineLayout.COLUMN_TRUNCATED) { text = "..."; }
            if (fit == RidgelineLayout.COLUMN_HIDDEN) { text = ""; }
            places.add([center, text, (labels == null) ? "" : metric[1],
                bolt > 0 && fit == RidgelineLayout.COLUMN_FULL]);
        }
        return places;
    }

    hidden function drawColumn(dc as Dc, x as Numeric, valueY as Numeric, labelY as Numeric,
            value as String, label as String, color as Number,
            valueFont as Graphics.FontType, labelFont as Graphics.FontType) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, valueY, valueFont, value,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(LABEL_COLOR, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, labelY, labelFont, label,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Status row above the date (issue #38): phone disconnected, do not
    // disturb, alarm set and the notification dot, each drawn only while its
    // state is active and centred as a group. ShowStatusIcons hides the
    // first three; the notification dot always shows.
    hidden function drawStatusRow(dc as Dc, settings as System.DeviceSettings) as Void {
        var items = [] as Array<Symbol>;
        if (mShowStatus) {
            if (settings.phoneConnected == false) { items.add(:phone); }
            if (settings.doNotDisturb == true)    { items.add(:dnd); }
            var alarms = settings.alarmCount;
            if (alarms != null && alarms > 0)     { items.add(:alarm); }
        }
        var count = settings.notificationCount;
        var showDot = count != null && count > 0;
        if (showDot) { items.add(:notify); }

        var n = items.size();
        var y = mH * RidgelineStatusLayout.ROW_Y;
        var gap = RidgelineStatusLayout.STATUS_GAP;
        var span = (n - 1) * gap;
        var x = mCx - (span / 2);
        for (var i = 0; i < n; i++) {
            drawStatusIcon(dc, items[i], x + (i * gap), y);
        }

        if (showDot && (Complications has :COMPLICATION_TYPE_NOTIFICATION_COUNT)) {
            var bounds = RidgelineStatusLayout.holdBounds(mH,
                dc.getFontHeight(Graphics.FONT_SMALL), x, x + span);
            mHitBoxes.add([bounds[0], bounds[1], bounds[2], bounds[3],
                Complications.COMPLICATION_TYPE_NOTIFICATION_COUNT]);
        }
    }

    // Each icon fits an 8x8 box centred on (x, y), drawn with primitives so
    // no font or bitmap is needed.
    hidden function drawStatusIcon(dc as Dc, item as Symbol, x as Number,
            y as Float) as Void {
        var yi = y.toNumber();
        dc.setPenWidth(2);
        if (item == :notify) {
            dc.setColor(mAccent, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x, y, 4);
        } else if (item == :phone) {
            // An "x": phone out of range or Bluetooth off.
            dc.setColor(DISCONNECTED_COLOR, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(x - 3, yi - 3, x + 3, yi + 3);
            dc.drawLine(x - 3, yi + 3, x + 3, yi - 3);
        } else if (item == :dnd) {
            // A ring with a bar through it, like a no-entry sign.
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(x, yi, 4);
            dc.drawLine(x - 3, yi, x + 3, yi);
        } else if (item == :alarm) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[x, yi - 4], [x + 4, yi + 4], [x - 4, yi + 4]]
                as Array<Graphics.Point2D>);
        }
    }

    // ------------------------------------------------------------ lifecycle

    function onEnterSleep() as Void {
        mLowPower = true;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        mLowPower = false;
        mMinuteKey = -1;    // first frame after waking is always rebuilt
        WatchUi.requestUpdate();
    }
}
