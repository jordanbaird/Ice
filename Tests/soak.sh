#!/bin/bash
# Records Ice's and WindowServer's memory at a fixed interval, to check that
# neither keeps growing while Ice runs (#530, #819).
#
# Usage: Tests/soak.sh [hours] [minutes-between-samples]   (default: 48 and 60)
#        sudo Tests/soak.sh ...   also records `footprint`, which counts the
#                                 WindowServer regions #819 leaked
#
# Output: a CSV in the current folder, one row per sample:
#   time,ice_rss_kb,windowserver_rss_kb,windowserver_footprint
# Leave Ice running with your usual settings, and the Mac awake, for the whole run.

set -u
hours="${1:-48}"
interval_minutes="${2:-60}"
samples=$(( hours * 60 / interval_minutes ))
csv="ice-soak-$(date +%Y%m%d-%H%M).csv"

rss_kb() {
    ps -axo rss=,comm= | awk -v name="$1" '$2 ~ "/"name"$" { sum += $1 } END { print sum + 0 }'
}

footprint_of_windowserver() {
    if [[ $EUID -eq 0 ]]; then
        footprint -p WindowServer 2>/dev/null | awk '/Footprint:/ { print $2 $3; exit }'
    fi
}

echo "time,ice_rss_kb,windowserver_rss_kb,windowserver_footprint" > "$csv"
echo "Writing $samples samples, every $interval_minutes min, to $csv"

for (( i = 0; i <= samples; i++ )); do
    if [[ $(rss_kb Ice) -eq 0 ]]; then
        echo "$(date '+%Y-%m-%d %H:%M:%S') Ice is not running; stopping." >&2
        break
    fi
    row="$(date '+%Y-%m-%d %H:%M:%S'),$(rss_kb Ice),$(rss_kb WindowServer),$(footprint_of_windowserver)"
    echo "$row" >> "$csv"
    echo "$row"
    (( i < samples )) && sleep $(( interval_minutes * 60 ))
done

echo "Done: $csv"
