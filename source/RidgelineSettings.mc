import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Garmin Connect cannot edit a side-loaded app's properties, so this menu is
// the editor.

// Accent colours offered on the watch, in the same order and with the same
// values as resources/settings/settings.xml.
module RidgelineColors {
    function values() as Lang.Array<Lang.Number> {
        return [0xFF5500, 0xFF0000, 0x00AA55, 0x00AAFF, 0xFFAA00, 0xFFFFFF];
    }

    function names() as Lang.Array<Lang.ResourceId> {
        return [
            Rez.Strings.ColorOrange, Rez.Strings.ColorRed, Rez.Strings.ColorGreen,
            Rez.Strings.ColorBlue, Rez.Strings.ColorYellow, Rez.Strings.ColorWhite
        ];
    }

    // Name of a colour value, or null if it is not one of the listed ones.
    function nameOf(color as Object or Null) as ResourceId or Null {
        return ridgelineNameOf(names(), values(), color);
    }
}

// Goal-ring sources, in RidgelineRing order and matching settings.xml.
module RidgelineRingSources {
    function values() as Lang.Array<Lang.Number> {
        return [RidgelineRing.STEPS, RidgelineRing.FLOORS,
                RidgelineRing.INTENSITY, RidgelineRing.BATTERY];
    }

    function names() as Lang.Array<Lang.ResourceId> {
        return [
            Rez.Strings.MetricSteps, Rez.Strings.MetricFloors,
            Rez.Strings.RingIntensityWeek, Rez.Strings.MetricBattery
        ];
    }
}

function ridgelineSetProperty(key as String, value as Properties.ValueType) as Void {
    Application.Properties.setValue(key, value);
    // Same path as a Garmin Connect change: reload into the view and redraw.
    Application.getApp().onSettingsChanged();
}

function ridgelineReadProperty(key as String) as Properties.ValueType or Null {
    try {
        return Application.Properties.getValue(key);
    } catch (e) {
        return null;
    }
}

// The view and menu use the same settings readers (issue #64).
function ridgelineGetProperty(key as String,
        fallback as Properties.ValueType) as Properties.ValueType {
    return ridgelineCoerceSetting(ridgelineReadProperty(key), fallback);
}

// Properties can arrive as the wrong type, and a non-Number accent
// crashes setColor and the lap-colour compare.
function ridgelineCoerceSetting(value as Properties.ValueType or Null,
        fallback as Properties.ValueType) as Properties.ValueType {
    if (fallback instanceof Lang.Boolean) {
        return (value instanceof Lang.Boolean) ? value : fallback;
    }
    if (fallback instanceof Lang.Number) {
        if (value instanceof Lang.Number) {
            return value;
        }
        if (value instanceof Lang.Long || value instanceof Lang.Float ||
            value instanceof Lang.Double) {
            return (value as Long or Float or Double).toNumber();
        }
        return fallback;
    }
    if (value == null) {
        return fallback;
    }
    return value;
}

// The goal-ring source in effect: an unknown id falls back to steps.
function ridgelineRingSource() as Lang.Number {
    var source = ridgelineGetProperty("RingSource", RidgelineRing.STEPS);
    return RidgelineRing.isValidSource(source)
        ? (source as Lang.Number) : RidgelineRing.STEPS;
}

function ridgelineDateFormat() as Lang.Number {
    // A preset is an exact numeric ID. Coercion could turn a fraction into one.
    return RidgelineDateFormat.orDefault(ridgelineReadProperty("DateFormat"));
}

// Pure part of ridgelineAccentColor: an accent that is not one of the listed
// colours (black would vanish on the black background) falls back to orange.
function ridgelineAccentOrDefault(value as Object or Null) as Lang.Number {
    return (RidgelineColors.nameOf(value) != null)
        ? (value as Lang.Number) : 0xFF5500;
}

// The accent colour in effect, shared by the view and the menu (issue #77).
function ridgelineAccentColor() as Lang.Number {
    return ridgelineAccentOrDefault(ridgelineGetProperty("AccentColor", 0xFF5500));
}

// The metric column i shows: an unknown id keeps that column's default.
function ridgelineColumnMetric(i as Lang.Number) as Lang.Number {
    var fallback = RidgelineMetrics.COLUMN_DEFAULTS[i] as Lang.Number;
    var id = ridgelineGetProperty(RidgelineMetrics.COLUMN_KEYS[i], fallback);
    return RidgelineMetrics.isValid(id) ? (id as Lang.Number) : fallback;
}

// Name for a value from parallel names/values lists, or null if absent.
function ridgelineNameOf(names as Lang.Array<Lang.ResourceId>,
        values as Lang.Array<Lang.Number>, value as Object or Null) as ResourceId or Null {
    for (var i = 0; i < values.size(); i++) {
        if (values[i] == value) {
            return names[i];
        }
    }
    return null;
}

function ridgelineSecondsVisible(show as Boolean, savePower as Boolean,
        doNotDisturb as Boolean, lowBattery as Boolean) as Boolean {
    return show && !(savePower && (doNotDisturb || lowBattery));
}

class RidgelineSettingsMenu extends WatchUi.Menu2 {

    function initialize() {
        Menu2.initialize({ :title => Rez.Strings.AppName });

        var accent = ridgelineAccentColor();
        Menu2.addItem(new WatchUi.MenuItem(
            Rez.Strings.AccentColorTitle, RidgelineColors.nameOf(accent),
            :accent, null));

        Menu2.addItem(new WatchUi.ToggleMenuItem(
            Rez.Strings.ShowSecondsTitle, null, :seconds,
            true.equals(ridgelineGetProperty("ShowSeconds", true)), null));

        Menu2.addItem(new WatchUi.ToggleMenuItem(
            Rez.Strings.SaveSecondsPowerTitle, null, :secondsPower,
            true.equals(ridgelineGetProperty("SaveSecondsPower", false)), null));

        Menu2.addItem(new WatchUi.MenuItem(
            Rez.Strings.DateFormatTitle,
            ridgelineNameOf(RidgelineDateFormat.names(), RidgelineDateFormat.values(),
                ridgelineDateFormat()), :dateFormat, null));

        Menu2.addItem(new WatchUi.ToggleMenuItem(
            Rez.Strings.ShowGoalRingTitle, null, :ring,
            true.equals(ridgelineGetProperty("ShowGoalRing", true)), null));

        var source = ridgelineRingSource();
        Menu2.addItem(new WatchUi.MenuItem(
            Rez.Strings.RingSourceTitle,
            ridgelineNameOf(RidgelineRingSources.names(), RidgelineRingSources.values(), source),
            :ringSource, null));

        Menu2.addItem(new WatchUi.ToggleMenuItem(
            Rez.Strings.ShowStatusIconsTitle, null, :status,
            true.equals(ridgelineGetProperty("ShowStatusIcons", true)), null));

        Menu2.addItem(new WatchUi.ToggleMenuItem(
            Rez.Strings.ShowMoveBarTitle, null, :moveBar,
            true.equals(ridgelineGetProperty("ShowMoveBar", true)), null));

        // One item per metric column (issue #20); ids are the property keys.
        var keys   = RidgelineMetrics.COLUMN_KEYS;
        var titles = RidgelineMetrics.columnTitles();
        for (var i = 0; i < keys.size(); i++) {
            var current = ridgelineColumnMetric(i);
            Menu2.addItem(new WatchUi.MenuItem(titles[i],
                ridgelineNameOf(RidgelineMetrics.names(), RidgelineMetrics.ids(), current),
                keys[i], null));
        }
    }
}

class RidgelineSettingsDelegate extends WatchUi.Menu2InputDelegate {

    hidden var mMenu as RidgelineSettingsMenu;

    function initialize(menu as RidgelineSettingsMenu) {
        Menu2InputDelegate.initialize();
        mMenu = menu;
    }

    function onSelect(item as MenuItem) as Void {
        var id = item.getId();
        if (id == :seconds) {
            ridgelineSetProperty("ShowSeconds", (item as WatchUi.ToggleMenuItem).isEnabled());
        } else if (id == :secondsPower) {
            ridgelineSetProperty("SaveSecondsPower", (item as WatchUi.ToggleMenuItem).isEnabled());
        } else if (id == :ring) {
            ridgelineSetProperty("ShowGoalRing", (item as WatchUi.ToggleMenuItem).isEnabled());
        } else if (id == :status) {
            ridgelineSetProperty("ShowStatusIcons", (item as WatchUi.ToggleMenuItem).isEnabled());
        } else if (id == :moveBar) {
            ridgelineSetProperty("ShowMoveBar", (item as WatchUi.ToggleMenuItem).isEnabled());
        } else if (id == :ringSource) {
            openPicker(item, "RingSource", Rez.Strings.RingSourceTitle,
                RidgelineRingSources.names(), RidgelineRingSources.values(),
                ridgelineRingSource());
        } else if (id == :accent) {
            openPicker(item, "AccentColor", Rez.Strings.AccentColorTitle,
                RidgelineColors.names(), RidgelineColors.values(),
                ridgelineAccentColor());
        } else if (id == :dateFormat) {
            openPicker(item, "DateFormat", Rez.Strings.DateFormatTitle,
                RidgelineDateFormat.names(), RidgelineDateFormat.values(),
                ridgelineDateFormat());
        } else if (id instanceof Lang.String) {
            // A metric column: the item id is its property key.
            var keys = RidgelineMetrics.COLUMN_KEYS;
            for (var i = 0; i < keys.size(); i++) {
                if (keys[i].equals(id)) {
                    openPicker(item, keys[i], RidgelineMetrics.columnTitles()[i],
                        RidgelineMetrics.names(), RidgelineMetrics.ids(),
                        ridgelineColumnMetric(i));
                }
            }
        }
    }

    // current is the value in effect, so the picker opens focused on it.
    hidden function openPicker(item as MenuItem, key as String, title as ResourceId,
            names as Array<ResourceId>, values as Array<Number>,
            current as Object or Null) as Void {
        WatchUi.pushView(
            new RidgelinePickerMenu(title, names, values, current),
            new RidgelinePickerDelegate(key, mMenu, item, names, values),
            WatchUi.SLIDE_LEFT);
    }
}

// A one-of-N list focused on the current value.
class RidgelinePickerMenu extends WatchUi.Menu2 {

    function initialize(title as ResourceId, names as Lang.Array<Lang.ResourceId>,
            values as Lang.Array<Lang.Number>, current as Object or Null) {
        Menu2.initialize({ :title => title });
        for (var i = 0; i < values.size(); i++) {
            Menu2.addItem(new WatchUi.MenuItem(names[i], null, values[i], null));
            if (values[i] == current) {
                Menu2.setFocus(i);
            }
        }
    }
}

class RidgelinePickerDelegate extends WatchUi.Menu2InputDelegate {

    hidden var mKey as String;
    // The parent menu and the row that opened this picker. setSubLabel alone
    // leaves the native row stale; updateItem pushes the new name to it.
    hidden var mParentMenu as Menu2;
    hidden var mParentItem as MenuItem;
    hidden var mNames as Array<ResourceId>;
    hidden var mValues as Array<Number>;

    function initialize(key as String, parentMenu as Menu2, parentItem as MenuItem,
            names as Array<ResourceId>, values as Array<Number>) {
        Menu2InputDelegate.initialize();
        mKey = key;
        mParentMenu = parentMenu;
        mParentItem = parentItem;
        mNames = names;
        mValues = values;
    }

    function onSelect(item as MenuItem) as Void {
        var value = item.getId() as Lang.Number;
        ridgelineSetProperty(mKey, value);
        mParentItem.setSubLabel(ridgelineNameOf(mNames, mValues, value));
        var index = mParentMenu.findItemById(mParentItem.getId() as Object);
        if (index >= 0) {
            mParentMenu.updateItem(mParentItem, index);
        }
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}
