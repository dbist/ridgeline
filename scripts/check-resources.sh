#!/usr/bin/env bash
# Cross-checks resource ids that only the compiler would otherwise catch, and
# CI cannot compile (issue #1). Plain grep over tracked files: no SDK needed.
# Prints one line per problem and exits non-zero if there are any.
#
# Run from the repository root: scripts/check-resources.sh
set -euo pipefail

cd "$(dirname "$0")/.."

STRINGS=resources/strings/strings.xml
PROPERTIES=resources/properties.xml
SETTINGS=resources/settings/settings.xml
DRAWABLES=resources/drawables/drawables.xml

problems=0
report() {
    echo "$1"
    problems=$((problems + 1))
}

# Tracked resource XML and the manifest: where @Strings/@Drawables refs live.
xml_files() {
    { echo manifest.xml; git ls-files 'resources/*.xml'; } | sort
}

# The extractors below wrap grep in `|| true`: under pipefail a file with no
# match must give an empty list, not end the script before the report.
refs() {
    local prefix=$1; shift
    { grep -ohE "${prefix}[A-Za-z0-9_]+" "$@" || true; } | sed "s/^${prefix}//" | sort -u
}

# id must be on the opening tag itself (<string id="..."), as in all of
# resources/ today; an id on a continuation line is not seen.
ids() {
    local tag=$1 file=$2
    { grep -oE "<${tag}[^>]*id=\"[^\"]+\"" "$file" || true; } |
        sed -E 's/.*id="([^"]+)".*/\1/' | sort -u
}

call_keys() {
    local fn
    for fn in "$@"; do
        { grep -ohE "${fn}\(\"[A-Za-z0-9_]+\"" source/*.mc || true; } |
            sed -E 's/.*\("([^"]+)"/\1/'
    done | sort -u
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# --- strings ---------------------------------------------------------------
ids string "$STRINGS" > "$tmp/strings"
# shellcheck disable=SC2046
refs '@Strings\.' $(xml_files) > "$tmp/xml_string_refs"
{ cat "$tmp/xml_string_refs"; refs 'Rez\.Strings\.' source/*.mc; } | sort -u > "$tmp/string_refs"

comm -23 "$tmp/string_refs" "$tmp/strings" | while read -r name; do
    echo "undefined string: @Strings.$name / Rez.Strings.$name has no <string id=\"$name\"> in $STRINGS"
done > "$tmp/out_strings_undefined"
comm -13 "$tmp/string_refs" "$tmp/strings" | while read -r name; do
    echo "unused string: <string id=\"$name\"> in $STRINGS is never referenced"
done > "$tmp/out_strings_unused"

# --- properties ------------------------------------------------------------
ids property "$PROPERTIES" > "$tmp/properties"
refs '@Properties\.' "$SETTINGS" > "$tmp/property_refs"
comm -23 "$tmp/property_refs" "$tmp/properties" | while read -r name; do
    echo "undefined property: @Properties.$name in $SETTINGS has no <property id=\"$name\"> in $PROPERTIES"
done > "$tmp/out_props_undefined"

# --- setting keys in source ------------------------------------------------
# Read by the face through property readers or in a loop from
# RidgelineMetrics.COLUMN_KEYS.
{
    call_keys getSetting ridgelineGetProperty ridgelineReadProperty
    # The whole initializer, from "COLUMN_KEYS =" to its closing "]", so a
    # multi-line array still counts.
    { sed -n '/COLUMN_KEYS *=/,/]/p' source/*.mc | grep -oE '"[A-Za-z0-9_]+"' || true; } | tr -d '"'
} | sort -u > "$tmp/read_keys"
# Any key the source names: the reads above plus the on-watch menu's calls.
{
    cat "$tmp/read_keys"
    call_keys ridgelineSetProperty
    { grep -ohE 'openPicker\([A-Za-z]+, *"[A-Za-z0-9_]+"' source/*.mc || true; } |
        sed -E 's/.*"([^"]+)"/\1/'
} | sort -u > "$tmp/source_keys"

comm -23 "$tmp/source_keys" "$tmp/properties" | while read -r name; do
    echo "unknown setting key: \"$name\" is used in source/ but has no <property id=\"$name\"> in $PROPERTIES"
done > "$tmp/out_keys_unknown"
comm -13 "$tmp/read_keys" "$tmp/properties" | while read -r name; do
    echo "unread setting: <property id=\"$name\"> in $PROPERTIES has no reader in source/"
done > "$tmp/out_keys_unread"

# --- settings list values --------------------------------------------------
# A list setting's entries in settings.xml must match, value and label in
# order, the arrays the on-watch menu builds its picker from (issue #66), and
# the property's default must be one of them.

# "value label" per <listEntry> of the setting for property $1. Assumes one
# <setting> and one <listEntry> per line, as in resources/ today.
settings_list() {
    awk -v key="$1" '
        /<setting / {
            cur = ""
            if (match($0, /propertyKey="@Properties\.[A-Za-z0-9_]+"/)) {
                cur = substr($0, RSTART + 25, RLENGTH - 26)
            }
        }
        cur == key && /<listEntry/ {
            v = $0; sub(/.*value="/, "", v); sub(/".*/, "", v)
            l = $0; sub(/.*>@Strings\./, "", l); sub(/<.*/, "", l)
            print v, l
        }
    ' "$SETTINGS"
}

# Elements of the array returned by function $3 in module $2 of file $1, one
# per line, with any "Rez.Strings." prefix dropped. The literal may end in a
# cast ("] as Array<...>;").
source_array() {
    awk -v mod="$2" -v fn="$3" '
        $0 ~ "^module " mod "[ {]" { inmod = 1; next }
        /^(module|class|function) / { inmod = 0 }
        inmod && $0 ~ "function " fn "\\(" { on = 1; next }
        on { buf = buf " " $0; if ($0 ~ /\]( +as [^;]*)?;/) { exit } }
        END {
            sub(/^[^[]*\[/, "", buf); sub(/\].*$/, "", buf)
            n = split(buf, parts, ",")
            for (i = 1; i <= n; i++) {
                p = parts[i]; gsub(/[ \t]/, "", p); sub(/^Rez\.Strings\./, "", p)
                if (p != "") { print p }
            }
        }
    ' "$1"
}

# Value of a constant, as a decimal number: "Module.NAME" is looked up in
# source/Module.mc, a bare NAME in $2; a literal is used as it is.
const_value() {
    local token=$1 file=$2 name=$1 raw
    if [[ $token == *.* ]]; then
        file="source/${token%%.*}.mc"
        name=${token#*.}
    fi
    if [[ $name =~ ^(0x[0-9A-Fa-f]+|[0-9]+)$ ]]; then
        raw=$name
    else
        raw=$({ grep -oE "const ${name} *= *(0x[0-9A-Fa-f]+|[0-9]+)" "$file" || true; } |
            head -1 | sed -E 's/.*= *//')
    fi
    if [ -z "$raw" ]; then
        echo "?$token"
    else
        echo $((raw))
    fi
}

# "value label" pairs from a module's values()/names()-style functions.
source_list() {
    local file=$1 mod=$2 values_fn=$3 names_fn=$4
    source_array "$file" "$mod" "$values_fn" |
        while read -r t; do const_value "$t" "$file"; done > "$tmp/src_values"
    source_array "$file" "$mod" "$names_fn" > "$tmp/src_names"
    paste -d' ' "$tmp/src_values" "$tmp/src_names"
}

normalise_settings() {
    while read -r v l; do echo "$((v)) $l"; done
}

# Property -> file, module, values function, names function.
list_sources=(
    "AccentColor source/RidgelineSettings.mc RidgelineColors values names"
    "RingSource source/RidgelineSettings.mc RidgelineRingSources values names"
    "DateFormat source/RidgelineDateFormat.mc RidgelineDateFormat values names"
    "LeftMetric source/RidgelineMetrics.mc RidgelineMetrics ids names"
    "MiddleMetric source/RidgelineMetrics.mc RidgelineMetrics ids names"
    "RightMetric source/RidgelineMetrics.mc RidgelineMetrics ids names"
)

{
    checked=" "
    for entry in "${list_sources[@]}"; do
        read -r key file mod values_fn names_fn <<< "$entry"
        checked="$checked$key "
        settings_list "$key" | normalise_settings > "$tmp/list_xml"
        source_list "$file" "$mod" "$values_fn" "$names_fn" > "$tmp/list_src"
        if [ ! -s "$tmp/list_xml" ]; then
            echo "settings list: $key has no <listEntry> in $SETTINGS"
        elif [ ! -s "$tmp/list_src" ]; then
            echo "settings list: could not read $mod.$values_fn()/$names_fn() in $file"
        elif ! cmp -s "$tmp/list_xml" "$tmp/list_src"; then
            echo "settings list: $key in $SETTINGS does not match $mod.$values_fn()/$names_fn() in $file" \
                "(settings: $(paste -sd, "$tmp/list_xml"); source: $(paste -sd, "$tmp/list_src"))"
        fi
        default=$({ grep -oE "<property id=\"$key\"[^>]*>[^<]+<" "$PROPERTIES" || true; } |
            sed -E 's/.*>([^<]+)<$/\1/')
        if [ -n "$default" ] && ! cut -d' ' -f1 "$tmp/list_xml" | grep -qxF "$((default))"; then
            echo "settings list: default $default of $key in $PROPERTIES is not one of its list values"
        fi
    done
    # A new list setting must be added to list_sources above.
    awk '/<setting / && match($0, /propertyKey="@Properties\.[A-Za-z0-9_]+"/) {
             cur = substr($0, RSTART + 25, RLENGTH - 26)
         }
         /<listEntry/ { print cur }' "$SETTINGS" | sort -u | while read -r key; do
        case "$checked" in
            *" $key "*) ;;
            *) echo "settings list: $key is a list in $SETTINGS but is not cross-checked; add it to list_sources in $0" ;;
        esac
    done
} > "$tmp/out_lists"

# --- reset defaults --------------------------------------------------------
# Reset to defaults (issue #100) writes RidgelineDefaults.keys()/values(). They
# must name every property in properties.xml exactly once, each with its
# declared default, or a reset would skip a setting or restore the wrong value.
DEFAULTS_FILE=source/RidgelineSettings.mc

# "key value" per <property>, numbers as decimal. Assumes one <property> per
# line, as in resources/ today.
awk '/<property / {
        id = $0; sub(/.*id="/, "", id); sub(/".*/, "", id)
        type = ""
        if (match($0, /type="[^"]+"/)) { type = substr($0, RSTART + 6, RLENGTH - 7) }
        v = ""
        if (match($0, />[^<]*</)) { v = substr($0, RSTART + 1, RLENGTH - 2) }
        print id, type, v
    }' "$PROPERTIES" | while read -r key type value; do
    if [ "$type" = number ] && [[ $value =~ ^(0x[0-9A-Fa-f]+|[0-9]+)$ ]]; then
        echo "$key $((value))"
    else
        echo "$key $value"
    fi
done | LC_ALL=C sort -k1,1 > "$tmp/defaults_xml"

source_array "$DEFAULTS_FILE" RidgelineDefaults keys | tr -d '"' > "$tmp/reset_keys"
source_array "$DEFAULTS_FILE" RidgelineDefaults values | while read -r t; do
    case "$t" in
        true|false) echo "$t" ;;
        *) const_value "$t" "$DEFAULTS_FILE" ;;
    esac
done > "$tmp/reset_values"

{
    nkeys=$(wc -l < "$tmp/reset_keys" | tr -d ' ')
    nvalues=$(wc -l < "$tmp/reset_values" | tr -d ' ')
    if [ "$nkeys" -eq 0 ] || [ "$nvalues" -eq 0 ]; then
        echo "reset defaults: could not read RidgelineDefaults.keys()/values() in $DEFAULTS_FILE"
    elif [ "$nkeys" -ne "$nvalues" ]; then
        echo "reset defaults: RidgelineDefaults.keys() has $nkeys entries but values() has $nvalues in $DEFAULTS_FILE"
    else
        sort "$tmp/reset_keys" | uniq -d | while read -r key; do
            echo "reset defaults: \"$key\" is listed more than once in RidgelineDefaults.keys()"
        done
        paste -d' ' "$tmp/reset_keys" "$tmp/reset_values" | LC_ALL=C sort -k1,1 > "$tmp/defaults_src"
        cut -d' ' -f1 "$tmp/defaults_xml" > "$tmp/defaults_xml_keys"
        sort -u "$tmp/reset_keys" > "$tmp/defaults_src_keys"
        comm -23 "$tmp/defaults_xml_keys" "$tmp/defaults_src_keys" | while read -r key; do
            echo "reset defaults: <property id=\"$key\"> in $PROPERTIES is missing from RidgelineDefaults in $DEFAULTS_FILE, so Reset to defaults would not restore it"
        done
        comm -13 "$tmp/defaults_xml_keys" "$tmp/defaults_src_keys" | while read -r key; do
            echo "reset defaults: \"$key\" in RidgelineDefaults has no <property id=\"$key\"> in $PROPERTIES"
        done
        LC_ALL=C join "$tmp/defaults_xml" "$tmp/defaults_src" | while read -r key want got; do
            if [ "$want" != "$got" ]; then
                echo "reset defaults: $key resets to $got but its default in $PROPERTIES is $want"
            fi
        done
    fi
} > "$tmp/out_reset_defaults"

# --- drawables -------------------------------------------------------------
ids bitmap "$DRAWABLES" > "$tmp/drawables"
# shellcheck disable=SC2046
refs '@Drawables\.' $(xml_files) > "$tmp/drawable_refs"
comm -23 "$tmp/drawable_refs" "$tmp/drawables" | while read -r name; do
    echo "undefined drawable: @Drawables.$name has no id=\"$name\" in $DRAWABLES"
done > "$tmp/out_drawables_undefined"
{ grep -oE 'filename="[^"]+"' "$DRAWABLES" || true; } | sed -E 's/filename="([^"]+)"/\1/' |
    while read -r file; do
        if [ ! -f "resources/drawables/$file" ]; then
            echo "missing drawable file: $DRAWABLES names $file, but resources/drawables/$file does not exist"
        fi
    done > "$tmp/out_drawables_missing"

# --- report ----------------------------------------------------------------
for f in "$tmp"/out_*; do
    while read -r line; do
        report "$line"
    done < "$f"
done

if [ "$problems" -gt 0 ]; then
    echo "$problems resource problem(s)"
    exit 1
fi
echo "resources consistent: $(wc -l < "$tmp/strings" | tr -d ' ') strings, $(wc -l < "$tmp/properties" | tr -d ' ') properties, $(wc -l < "$tmp/drawables" | tr -d ' ') drawables"
