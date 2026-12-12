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
        if (value instanceof Lang.Number &&
            ridgelineNameOf(names(), values(), value) != null) {
            return value;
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
