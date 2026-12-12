import Toybox.Lang;

module RidgelineDateFormat {
    // Persisted values. Append new presets without renumbering these.
    const DEFAULT = 0;
    const MONTH_DAY = 1;
    const DAY_MONTH = 2;

    function values() as Lang.Array<Lang.Number> {
        return [DEFAULT, MONTH_DAY, DAY_MONTH];
    }

    function names() as Lang.Array<Lang.ResourceId> {
        return [
            Rez.Strings.DateFormatWeekdayDayMonth, Rez.Strings.DateFormatMonthDay,
            Rez.Strings.DateFormatDayMonth
        ];
    }

    function orDefault(value as Object or Null) as Lang.Number {
        // Widen the small preset IDs so comparisons keep the stored precision.
        var presets = values();
        for (var i = 0; i < presets.size(); i++) {
            var id = presets[i];
            if ((value instanceof Lang.Number && value == id) ||
                (value instanceof Lang.Long && value == id.toLong()) ||
                (value instanceof Lang.Float && value == id.toFloat()) ||
                (value instanceof Lang.Double && value == id.toDouble())) {
                return id;
            }
        }
        return DEFAULT;
    }

    function formatDate(preset as Lang.Number, weekday as Lang.String,
            day as Lang.Number, month as Lang.String) as Lang.String {
        var shortMonth = month.toUpper();
        if (preset == MONTH_DAY) {
            return Lang.format("$1$ $2$", [shortMonth, day.format("%d")]);
        }
        if (preset == DAY_MONTH) {
            return Lang.format("$1$ $2$", [day.format("%d"), shortMonth]);
        }
        return Lang.format("$1$  $2$ $3$", [
            weekday.toUpper(), day.format("%02d"), shortMonth
        ]);
    }
}
