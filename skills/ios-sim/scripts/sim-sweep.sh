#!/bin/bash
# Frees what agents leave running. It touches only simulators reserved with sim-pool.sh, and never deletes one:
#   - shuts down a booted one nothing has used for IOS_SIM_IDLE_MINUTES (default 10): no helper touched it, it has not
#     booted since, and no process outside it names its UDID. Its holder keeps it, and sim-boot.sh boots it again.
#   - frees one whose holder's checkout is gone.
# It also ends the `log stream` processes xcodebuild starts and leaves running when it exits (parent launchd): each
# one otherwise runs until a reboot.
#
#   sim-sweep.sh
#
# sim-boot.sh runs it when there is no room. Run it on a schedule to free memory sooner.
set -uo pipefail
source "$(cd "$(dirname "$0")" && pwd)/common.sh" || exit
[[ $# -eq 0 ]] || { echo "usage: ${0##*/}" >&2; exit 2; }
idle_minutes="$IOS_SIM_IDLE_MINUTES"

ps -axo pid=,ppid=,command= | while read -r pid ppid command; do
    [[ $ppid == 1 && "$command" == '/usr/bin/log stream --predicate process contains "Xcode" '* ]] || continue
    kill "$pid" 2> /dev/null && echo "Ended the orphaned Xcode log stream $pid."
done

rows="$(simulator_rows)" || { echo "Could not read the simulator list; left every simulator alone." >&2; exit 75; }
take_slot 6 pool 60 || exit 75
busy="$(busy_simulators)"
for id in $(ls "$SIM_RESERVED" 2> /dev/null); do
    [[ $id =~ $UDID_PATTERN ]] || continue
    IFS="$(printf '\t')" read -r state name last <<< "$(printf '%s\n' "$rows" | awk -F'\t' -v id="$id" '$1 == id { print $2 "\t" $3 "\t" $4 }')"
    gone=0
    [[ -n "$(sim_holder "$id")" ]] || gone=1
    if [[ "$state" == Booted ]] && { [[ $gone == 1 ]] || sim_idle "$id" "$last" "$idle_minutes" "$busy"; }; then
        xcrun simctl shutdown "$id" 6>&- || continue
        echo "Shut down $name ($id): $(if [[ $gone == 1 ]]; then echo "its checkout is gone"; else echo "unused for $idle_minutes minutes or more"; fi)."
    fi
    [[ $gone == 0 ]] || rm -f "${SIM_RESERVED:?}/${id:?}"
done
exit 0
