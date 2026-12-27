#!/bin/bash
# Lists the simulators outside the pool, and deletes them when told to. Deleting erases their apps and data for good, so
# without --delete it only lists. For when the person asks for a cleanup, not for an agent to run on its own idea.
#
#   sim-clean.sh [filters]             list them, largest first: size, last use, iOS version, name
#   sim-clean.sh --delete UDID...      delete exactly these
#   sim-clean.sh [filters] --delete    delete everything the filters match
#
#   --unused-days N    only ones not used for N days
#   --unavailable      only ones whose iOS version is not installed in this Xcode, so they cannot boot
#
# It never deletes a simulator that is in the pool, reserved, not shut down, or named by a running process. Those that
# are outside the pool are listed with the reason they are kept. sim-pool.sh delete removes pool simulators.
set -euo pipefail
source "$(cd "$(dirname "$0")" && pwd)/common.sh"
usage() { echo "usage: ${0##*/} [--unused-days N] [--unavailable] [--delete [UDID...]]" >&2; exit 2; }

days="" unavailable="" delete="" picked=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --unused-days) [[ "${2:-}" =~ ^[1-9][0-9]{0,4}$ ]] || usage; days="$2"; shift ;;
        --unavailable) unavailable=1 ;;
        --delete) delete=1 ;;
        *) [[ -n "$delete" && "$1" =~ $UDID_PATTERN ]] || usage; picked+=("$1") ;;
    esac
    shift
done
[[ ${#picked[@]} -eq 0 || -z "$days$unavailable" ]] || usage
[[ -z "$delete" || ${#picked[@]} -gt 0 || -n "$days$unavailable" ]] || usage

# Every simulator outside the pool as "bytes, UDID, state, last use in Unix seconds or 0, yes or no for an installed
# runtime, runtime, name, data folder" lines, largest first.
read_all() {
    local json pool
    need_tool jq || exit 1
    pool="$(pool_rows | cut -d' ' -f1)"
    json="$(xcrun simctl list -j devices 2> /dev/null 6>&- 8>&-)" && [[ -n "$json" ]] &&
        all="$(printf '%s' "$json" | jq -r --arg pool "$pool" '($pool | split("\n")) as $pool
            | [.devices | to_entries[] | (.key | sub(".*SimRuntime\\."; "") | sub("-"; " ") | gsub("-"; ".")) as $runtime
                | .value[] | select(.udid as $id | $pool | index($id) | not)
                | [.dataPathSize // 0, .udid, .state, ((.lastUsedAt // .lastBootedAt // "") | try fromdateiso8601 catch 0),
                    (if .isAvailable == false then "no" else "yes" end), $runtime, .name, .dataPath // "-"]]
            | sort_by(-.[0])[] | @tsv')" || { echo "Could not read the simulator list." >&2; exit 75; }
    busy="$(busy_simulators || true)"
}
# Why simulator $1, in state $2, must stay, or nothing.
kept() {
    if [[ -n "$(sim_holder "$1")" ]]; then describe_holder "$1"
    elif [[ "$2" != Shutdown ]]; then echo "$2" | tr '[:upper:]' '[:lower:]'
    elif printf '%s\n' "$busy" | grep -qx "$1"; then echo "in use by a running process"; fi
}
# Whether a simulator last used at $1, with data folder $2, passes --unused-days. One never used counts from when its
# files last changed, and does not pass when that is unknown.
old_enough() {
    [[ -n "$days" ]] || return 0
    if (( $1 > 0 )); then (( $(date +%s) - $1 >= days * 86400 )); return; fi
    [[ -d "$2" && -z "$(find "$2" -maxdepth 0 -mtime "-$days" 2> /dev/null)" ]]
}
show() {
    local used=never
    (( $3 == 0 )) || used="$(date -r "$3" +%Y-%m-%d 2> /dev/null || date -d "@$3" +%Y-%m-%d)"
    printf '%s  %6s MB  %-10s  %s%s, %s%s\n' "$1" $(( $2 / 1048576 )) "$used" "$5" \
        "$([[ "$4" == yes ]] || echo " (not installed)")" "$6" "${7:+  [kept: $7]}"
}

read_all
if [[ ${#picked[@]} -eq 0 ]]; then
    count=0 total=0
    while IFS="$(printf '\t')" read -r size id state used installed runtime name data; do
        [[ -n "$id" ]] || continue
        [[ -z "$unavailable" || "$installed" == no ]] && old_enough "$used" "$data" || continue
        why="$(kept "$id" "$state")"
        show "$id" "$size" "$used" "$installed" "$runtime" "$name" "$why"
        [[ -z "$why" ]] || continue
        picked+=("$id") count=$((count + 1)) total=$((total + size))
    done <<< "$all"
    echo "$count can be deleted, $((total / 1048576)) MB in all." >&2
    if [[ -z "$delete" ]]; then
        (( count == 0 )) || echo "Deleting one erases its apps and data for good. To delete: ${0##*/} --delete UDID..., or add --delete to a filter." >&2
        exit 0
    fi
    (( count > 0 )) || exit 0
fi

# Both slots, so that nothing reserves or boots one of these through the helpers meanwhile.
SLOT_LABEL="sim-clean.sh" take_slot 8 simulator-boot 60 || exit 75
SLOT_LABEL="sim-clean.sh" take_slot 6 pool 60 || exit 75
failed=0
for id in "${picked[@]}"; do
    read_all
    row="$(printf '%s\n' "$all" | awk -F'\t' -v id="$id" '$2 == id')"
    if [[ -z "$row" ]]; then
        if in_pool "$id"; then why="it is in the pool"; else why="there is no such simulator"; fi
    else
        why="$(kept "$id" "$(printf '%s' "$row" | cut -f3)")"
        [[ -n "$why" ]] || old_enough "$(printf '%s' "$row" | cut -f4)" "$(printf '%s' "$row" | cut -f8)" || why="it was just used"
    fi
    if [[ -n "$why" ]]; then echo "Kept $id: $why." >&2; failed=1; continue; fi
    if xcrun simctl delete "$id" 6>&- 8>&-; then echo "Deleted $(printf '%s' "$row" | cut -f7) ($id)."
    else echo "Could not delete $id." >&2; failed=1; fi
done
exit $failed
