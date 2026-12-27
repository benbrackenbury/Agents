#!/bin/bash
# Boots a simulator through the Mac's one simulator-boot slot, once fewer than IOS_SIM_CAP (default 2) are booted and
# free memory has room for one more. Prints the UDID when it has finished booting.
#
#   sim-boot.sh <UDID or name>
#
# A simulator that is already booted is returned at once. Otherwise it waits, up to IOS_SIM_WAIT seconds (default
# 1200), first for the slot and then for room, printing which simulators are booted and whose they are. It exits 75
# when the wait runs out or the simulator list cannot be read. A pool simulator boots only for the agent that reserved it
# with sim-pool.sh, and is slimmed the first time; IOS_SIM_SLIM=0 boots it stock.
set -euo pipefail
source "$(cd "$(dirname "$0")" && pwd)/common.sh"
[[ $# -eq 1 ]] || { echo "usage: ${0##*/} <UDID or name>" >&2; exit 2; }
wait_for=$IOS_SIM_WAIT

state_of() { simulator_rows | awk -F'\t' -v id="$1" '$1 == id { print $2 }'; }

rows="$(simulator_rows)" || { echo "Could not read the simulator list." >&2; exit 75; }
if [[ $1 =~ $UDID_PATTERN ]]; then
    udid=$1
else
    # A name can match more than one simulator: prefer one that is booted.
    udid="$(printf '%s\n' "$rows" | awk -F'\t' -v n="$1" '$3 == n { print ($2 == "Booted" ? 0 : 1) "\t" $1 }' | sort | head -1 | cut -f2)"
fi
state="$(printf '%s\n' "$rows" | awk -F'\t' -v id="$udid" '$1 == id { print $2 }')"
[[ -n "$udid" && -n "$state" ]] || { echo "No simulator called $1." >&2; exit 1; }
pooled=0
if in_pool "$udid"; then
    pooled=1
    owner="$(sim_owner)" || exit 1
    take_slot 6 pool 60 || exit 75
    if [[ "$(sim_holder "$udid")" != "$owner" ]]; then
        echo "$1 ($udid) is $(describe_holder "$udid"), not by you. Get one with sim-pool.sh reserve." >&2
        exit 1
    fi
    touch_simulator "$udid"
    drop_slot 6
fi
touch_simulator "$udid"

if [[ "$state" != Booted ]]; then
    SLOT_LABEL="sim-boot.sh $1" take_slot 8 simulator-boot "$wait_for" || exit 75
    if [[ "$(state_of "$udid")" != Booted ]]; then
        wait_for_simulator_room "$wait_for" || exit 75
        # Slimming keeps services off until `simslim off`, so a simulator outside the pool is left as it is.
        if [[ "$IOS_SIM_SLIM" != 0 && $pooled == 1 ]] && ! is_slim "$udid"; then
            need_tool simslim || exit 1
            echo "Slimming $1 ($udid) as it boots." >&2
            slim_simulator "$udid" 8>&- || { echo "Could not slim it; booting it stock." >&2; xcrun simctl boot "$udid" 8>&- || true; }
        else
            xcrun simctl boot "$udid" 8>&- || true
        fi
    fi
fi
xcrun simctl bootstatus "$udid" -b > /dev/null 8>&-
[[ "$(state_of "$udid")" == Booted ]] || { echo "$1 ($udid) did not boot." >&2; exit 1; }
touch_simulator "$udid"
printf '%s\n' "$udid"
