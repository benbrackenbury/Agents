#!/bin/bash
# Reserves simulators from the Mac's pool, so that no two agents ever drive the same one.
#
#   sim-pool.sh reserve [iphone|ipad|UDID]   print a simulator that is yours until you free it (the same one if you
#                                            hold one), or that exact one
#   sim-pool.sh free [UDID]                  shut it down and give it back; without a UDID, every one you hold
#   sim-pool.sh list                         show each one, its state, who holds it and the services it keeps
#   sim-pool.sh add [iphone|ipad] [--device TYPE] [--runtime ID] [--keep CATEGORY,...]
#                                            create a simulator, add it to the pool and reserve it for you. --keep names
#                                            simslim categories to leave on, such as health,pim
#   sim-pool.sh delete UDID                  delete one that add or reserve created and no other agent holds
#
# reserve takes a free simulator, or one whose holder's checkout is gone, or one its holder has not used for
# IOS_SIM_LEASE_MINUTES (default 30). Otherwise it waits up to IOS_SIM_WAIT seconds (default 1200), then exits 75. It
# never hands out a simulator that is booted without a reservation: someone outside the pool is using it.
#
# A person can put simulators of their own in the pool: IOS_SIM_HOME/shared-simulators, one "<UDID> <iphone|ipad> <name>"
# per line. delete never touches those, and while that file exists reserve creates nothing; only add does. Without it,
# reserve creates them as they are needed. Either way the pool holds at most IOS_SIM_POOL_SIZE simulators (default 4).
# When it is full, delete a free one to add another kind.
set -euo pipefail
source "$(cd "$(dirname "$0")" && pwd)/common.sh"
usage() { sed -n '/^#   sim-pool/,/^#$/p' "$0" | sed 's/^# *//' >&2; exit 2; }
CATEGORIES=" widgets siri search icloud store pim web family health photos apps messaging connectivity telemetry mdm other "
field() { printf '%s\n' "$rows" | awk -F'\t' -v id="$1" -v n="$2" '$1 == id { print $n }'; }
read_rows() { rows="$(simulator_rows)" || { echo "Could not read the simulator list." >&2; exit 75; }; }

# Records the reservation, then prints the simulator. The caller holds the pool slot.
give() {
    mkdir -p "$SIM_RESERVED"
    printf '%s\n' "$owner" > "$SIM_RESERVED/$1"
    touch_simulator "$1"
    echo "$1"
}

# Creates a simulator of kind $1, type $2, runtime $3 (empty for the newest) and adds it to the pool, keeping the
# simslim categories $4 on. Prints its UDID. The caller holds the pool slot.
create() {
    local id name
    name="Pool $1 $(( $(pool_rows | wc -l) + 1 ))"
    if [[ -n "$3" ]]; then id="$(xcrun simctl create "$name" "$2" "$3" 6>&-)" || return 2
    else id="$(xcrun simctl create "$name" "$2" 6>&-)" || return 2; fi
    [[ "$id" =~ $UDID_PATTERN ]] || { echo "simctl create returned an invalid UDID: $id" >&2; return 2; }
    if [[ -n "$4" ]]; then
        mkdir -p "$IOS_SIM_HOME/profiles"
        jq --arg keep "$4" '.except = (.except + ($keep | split(",")) | unique)' \
            "${IOS_SIM_PROFILE:-$SIM_SCRIPTS/simslim-profile.json}" > "$IOS_SIM_HOME/profiles/$id.json"
        name="$name, keeps $4"
    fi
    printf '%s %s %s\n' "$id" "$1" "$name" >> "$IOS_SIM_HOME/pool"
    echo "$id"
}
# How many pool simulators exist. One deleted outside the pool does not count.
pool_count() {
    local id
    for id in $(pool_rows | cut -d' ' -f1); do field "$id" 1; done | wc -l
}
pool_size="$IOS_SIM_POOL_SIZE"
default_device() { if [[ "$1" == ipad ]]; then echo "$IOS_SIM_IPAD"; else echo "$IOS_SIM_IPHONE"; fi; }

# Prints a simulator of kind $1, or the one with UDID $1, for this owner, or fails when there is none now. The caller holds the pool slot.
pick() {
    local ids id state busy
    # Entries whose simulator was deleted are skipped.
    ids="$(pool_rows | awk -v want="$1" '$1 == want || $2 == want { print $1 }')"
    for id in $ids; do
        [[ -n "$(field "$id" 2)" ]] || continue
        [[ "$(sim_holder "$id")" != "$owner" ]] || { give "$id"; return 0; }
    done
    for id in $ids; do
        state="$(field "$id" 2)"
        [[ -n "$state" && -z "$(sim_holder "$id")" ]] || continue
        if [[ "$state" != Shutdown ]]; then
            # Booted with a reservation left by a checkout that is gone; without one, it is not ours to take.
            [[ -f "$SIM_RESERVED/$id" ]] || continue
            xcrun simctl shutdown "$id" 6>&- || continue
        fi
        give "$id"; return 0
    done
    if [[ "$1" =~ ^ip && ! -f "$IOS_SIM_HOME/shared-simulators" ]] && (( $(pool_count) < pool_size )); then
        id="$(create "$1" "$(default_device "$1")" "" "")" || return 2
        give "$id"; return 0
    fi
    busy="$(busy_simulators)" || true
    for id in $ids; do
        [[ -n "$(field "$id" 2)" && -n "$(sim_holder "$id")" ]] || continue
        sim_idle "$id" "$(field "$id" 4)" "$IOS_SIM_LEASE_MINUTES" "$busy" || continue
        [[ "$(field "$id" 2)" == Shutdown ]] || xcrun simctl shutdown "$id" 6>&- || continue
        echo "Took over $(field "$id" 3) ($id), which was $(describe_holder "$id") and unused." >&2
        give "$id"; return 0
    done
    return 1
}

list() {
    local id kind name
    read_rows
    pool_rows | while read -r id kind name; do
        printf '%s  %-6s  %-8s  %s  (%s)\n' "$id" "$kind" "$(field "$id" 2 | grep . || echo missing)" "$name" "$(describe_holder "$id")"
    done
}

reserve() {
    local kind="$1" deadline next_note=0 status udid
    owner="$(sim_owner)" || exit 1
    deadline=$(( $(date +%s) + IOS_SIM_WAIT ))
    while :; do
        SLOT_LABEL="sim-pool.sh reserve" take_slot 6 pool 60 || exit 75
        read_rows
        status=0
        udid="$(pick "$kind")" || status=$?
        drop_slot 6
        case $status in
            0) echo "$udid"; return 0 ;;
            2) echo "Could not create a simulator for the pool." >&2; exit 1 ;;
        esac
        if ! pool_rows | awk -v want="$kind" '$1 == want || $2 == want { found = 1 } END { exit !found }'; then
            { echo "The pool has no $kind. Use sim-pool.sh add, after deleting a free one if the pool is full ($pool_size):"; list; } >&2
            exit 1
        fi
        if (( $(date +%s) >= deadline )); then
            { echo "No $kind came free. The pool:"; list; echo "Do other work and try again later."; } >&2
            exit 75
        fi
        if (( $(date +%s) >= next_note )); then
            { echo "Waiting for a free $kind. The pool:"; list; } >&2
            next_note=$(( $(date +%s) + 60 ))
        fi
        sleep 5
    done
}

free() {
    local id failed=0
    owner="$(sim_owner)" || exit 1
    take_slot 6 pool 60 || exit 75
    if [[ -n "$1" && "$(sim_holder "$1")" != "$owner" ]]; then
        echo "$1 is $(describe_holder "$1"), not by you." >&2
        exit 1
    fi
    for id in ${1:-$(ls "$SIM_RESERVED" 2> /dev/null)}; do
        [[ "$id" =~ $UDID_PATTERN && "$(sim_holder "$id")" == "$owner" ]] || continue
        xcrun simctl shutdown "$id" 2> /dev/null 6>&- || true
        read_rows
        # Still booted means still using memory: keep the reservation rather than strand it.
        if [[ "$(field "$id" 2)" =~ ^Boot ]]; then echo "Could not shut $id down; it is still yours." >&2; failed=1; continue; fi
        rm -f "${SIM_RESERVED:?}/${id:?}"
        echo "Freed $id." >&2
    done
    return $failed
}

add() {
    local kind=iphone device="" runtime="" keep="" category id
    if [[ "${1:-}" =~ ^(iphone|ipad)$ ]]; then kind="$1"; shift; fi
    while [[ $# -gt 0 ]]; do
        [[ $# -ge 2 ]] || usage
        case "$1" in
            --device) device="$2" ;;
            --runtime) runtime="$2" ;;
            --keep) keep="$2" ;;
            *) usage ;;
        esac
        shift 2
    done
    for category in $(echo "$keep" | tr ',' ' '); do
        [[ "$CATEGORIES" == *" $category "* ]] || { echo "Unknown category $category. Known:$CATEGORIES" >&2; exit 2; }
    done
    owner="$(sim_owner)" || exit 1
    need_tool jq || exit 1
    SLOT_LABEL="sim-pool.sh add" take_slot 6 pool 60 || exit 75
    read_rows
    if (( $(pool_count) >= pool_size )); then
        { echo "The pool is full ($pool_size). Reserve one of these, or delete a free one that nobody needs first:"; list; } >&2
        exit 1
    fi
    id="$(create "$kind" "${device:-$(default_device "$kind")}" "$runtime" "$keep")" || { echo "Could not create the simulator." >&2; exit 1; }
    give "$id"
}

delete() {
    local holder kept
    owner="$(sim_owner)" || exit 1
    SLOT_LABEL="sim-pool.sh delete" take_slot 6 pool 60 || exit 75
    if grep -q "^$1" "$IOS_SIM_HOME/shared-simulators" 2> /dev/null; then
        echo "$1 was put in the pool by a person, so only they delete it." >&2; exit 1
    fi
    in_pool "$1" || { echo "$1 is not a pool simulator." >&2; exit 1; }
    holder="$(sim_holder "$1")"
    [[ -z "$holder" || "$holder" == "$owner" ]] || { echo "$1 is $(describe_holder "$1"), not by you." >&2; exit 1; }
    read_rows
    if [[ -z "$holder" && ! -f "$SIM_RESERVED/$1" && "$(field "$1" 2)" =~ ^Boot ]]; then
        echo "$1 is booted without a reservation: someone may be using it." >&2; exit 1
    fi
    if [[ -n "$(field "$1" 2)" ]]; then
        xcrun simctl shutdown "$1" > /dev/null 2>&1 6>&- || true
        xcrun simctl delete "$1" 6>&- || { echo "Could not delete $1." >&2; exit 1; }
    fi
    kept="$(grep -v "^$1 " "$IOS_SIM_HOME/pool" || true)"
    printf '%s' "${kept:+$kept
}" > "$IOS_SIM_HOME/pool"
    rm -f "${SIM_RESERVED:?}/${1:?}" "${SIM_USE:?}/${1:?}" "${IOS_SIM_HOME:?}/profiles/${1:?}.json"
    echo "Deleted $1." >&2
}

case "${1:-}" in
    reserve)
        [[ $# -le 2 ]] && [[ "${2:-iphone}" =~ ^(iphone|ipad)$ || "${2:-}" =~ $UDID_PATTERN ]] || usage
        reserve "${2:-iphone}"
        ;;
    free) [[ $# -le 2 ]] || usage; free "${2:-}" ;;
    add) shift; add "$@" ;;
    delete) [[ $# -eq 2 && "$2" =~ $UDID_PATTERN ]] || usage; delete "$2" ;;
    list) [[ $# -eq 1 ]] || usage; list ;;
    *) usage ;;
esac
