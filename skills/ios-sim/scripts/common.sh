# Shared by the ios-sim helpers. Source it; do not run it.
# The state every agent on this Mac shares lives in IOS_SIM_HOME:
#   locks/                 the build, boot and pool slots        reservations/    <UDID> files naming who holds each one
#   shared-simulators      pool simulators a person chose         pool             pool simulators sim-pool.sh created
#   profiles/              <UDID>.json slimming profiles of simulators added with services kept on
#   cache/SourcePackages/  Swift packages shared by checkouts    simulator-use/   <UDID> files touched on each use
# Settings are IOS_SIM_* variables. An optional ~/.config/ios-sim/config holds this Mac's own, one NAME=value per line,
# taken literally but for a leading ~/; the environment wins. Every helper on one Mac must use the same IOS_SIM_HOME, or each folder gets
# its own build slot.
# Written for macOS's /bin/bash 3.2: no {fd} redirections, mapfile or associative arrays.
IOS_SIM_CONFIG="${IOS_SIM_CONFIG:-$HOME/.config/ios-sim/config}"
if [[ -f "$IOS_SIM_CONFIG" ]]; then
    while IFS='=' read -r _name _value || [[ -n "$_name" ]]; do
        [[ "$_name" =~ ^IOS_SIM_[A-Z_]+$ ]] || continue
        [[ -n "${!_name:-}" ]] || export "$_name=${_value/#\~\//$HOME/}"
    done < "$IOS_SIM_CONFIG"
    unset _name _value
fi
export IOS_SIM_HOME="${IOS_SIM_HOME:-$HOME/.ios-sim}"
SIM_SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# Every other setting's default. references/setup.md describes them.
: "${IOS_SIM_POOL_SIZE:=4}"           # most simulators in the pool
: "${IOS_SIM_CAP:=2}"                 # most simulators booted at once
: "${IOS_SIM_NEED_MB:=1536}"          # free memory one more simulator needs
: "${IOS_SIM_RESERVE_MB:=4096}"       # free memory to keep on top, for builds and everything else
: "${IOS_SIM_WAIT:=1200}"             # seconds to wait for a simulator, or for room to boot one
: "${IOS_SIM_BUILD_WAIT:=3600}"       # seconds to wait for the build slot
: "${IOS_SIM_IDLE_MINUTES:=10}"       # unused for this long, a simulator may be shut down
: "${IOS_SIM_LEASE_MINUTES:=30}"      # unused for this long, it may go to another agent
: "${IOS_SIM_IPHONE:=iPhone 17}"      # device types to create
: "${IOS_SIM_IPAD:=iPad Pro 13-inch (M5)}"
: "${IOS_SIM_SLIM:=1}"                # 0 keeps every simulator stock
: "${IOS_SIM_PROFILE:=$SIM_SCRIPTS/simslim-profile.json}"
# Refuses a bad value: bash would read a word as 0, which could mean no limit or no room, ever.
for _name in POOL_SIZE CAP NEED_MB RESERVE_MB WAIT BUILD_WAIT IDLE_MINUTES LEASE_MINUTES; do
    _name="IOS_SIM_$_name"
    [[ "${!_name}" =~ ^(0|[1-9][0-9]*)$ ]] || { echo "$_name must be a whole number, not '${!_name}'." >&2; return 64; }
done
unset _name
[[ -f "$IOS_SIM_PROFILE" ]] || { echo "IOS_SIM_PROFILE is not a file: $IOS_SIM_PROFILE" >&2; return 64; }
SIM_LOCKS="$IOS_SIM_HOME/locks"
SIM_RESERVED="$IOS_SIM_HOME/reservations"
SIM_USE="$IOS_SIM_HOME/simulator-use"
UDID_PATTERN='^[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}$'

# The selected Xcode, or /Applications/Xcode.app when xcode-select points at the Command Line Tools.
if [[ -z "${DEVELOPER_DIR:-}" ]]; then
    DEVELOPER_DIR="$(xcode-select -p 2> /dev/null || true)"
    case "$DEVELOPER_DIR" in '' | */CommandLineTools*) DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ;; esac
fi
export DEVELOPER_DIR

# Fails, naming the command that installs it, when a tool the helpers need is not on PATH.
need_tool() {
    local install
    command -v "$1" > /dev/null && return 0
    case "$1" in
        axe) install="brew install cameroncooke/axe/axe" ;;
        simslim) install="brew install mobai-app/tap/simslim" ;;
        *) install="brew install $1" ;;
    esac
    echo "$1 is not installed. Install it with: $install" >&2
    return 1
}

# Takes a Mac-wide slot on file descriptor $1, named $2, waiting at most $3 seconds, and records who holds it.
# Answers 75 (EX_TEMPFAIL) when the slot stayed busy. The lock is the kernel's flock on the open file, so it frees
# itself when this shell exits, however it exits. Close the descriptor in children: run them with `N>&-`.
# It polls with `lockf -t 0` every two seconds: macOS's `lockf -t N` busy-waits, a whole core per waiter.
take_slot() {
    local fd="$1" name="$2" wait="$3" deadline
    mkdir -p "$SIM_LOCKS"
    eval "exec $fd>> \"\$SIM_LOCKS/\$name.lock\""
    if ! lockf -s -t 0 "$fd"; then
        echo "Waiting up to ${wait}s for the $name slot. Holder: $(cat "$SIM_LOCKS/$name.holder" 2> /dev/null || echo unknown)" >&2
        deadline=$((SECONDS + wait))
        until lockf -s -t 0 "$fd"; do
            if (( SECONDS >= deadline )); then
                echo "The $name slot stayed busy for ${wait}s. Holder: $(cat "$SIM_LOCKS/$name.holder" 2> /dev/null || echo unknown). Try again later." >&2
                eval "exec $fd>&-"
                return 75
            fi
            sleep 2
        done
    fi
    printf '%s, pid %s, in %s, since %s\n' "${SLOT_LABEL:-${0##*/}}" "$$" "$PWD" "$(date '+%H:%M:%S')" > "$SIM_LOCKS/$name.holder"
}

drop_slot() { eval "exec $1>&-"; }

# Every simulator as "udid<TAB>state<TAB>name<TAB>last boot, in Unix seconds or 0" lines. Fails, rather than printing
# nothing, when simctl cannot answer: an unreadable list must never read as "nothing is booted".
# A Mac with no simulators answers with no lines.
simulator_rows() {
    local json
    need_tool jq || return 1
    json="$(xcrun simctl list -j devices 2> /dev/null)" && [[ -n "$json" ]] || return 1
    printf '%s' "$json" | jq -r '.devices[][] | [.udid, .state, .name, ((.lastUsedAt // "") | try fromdateiso8601 catch 0)] | @tsv'
}

# Whether a simulator has simslim's disabled services in its launchd overrides, booted or not.
is_slim() {
    local overrides="/private/var/tmp/com.apple.CoreSimulator.SimDevice.$1/disabled.plist" count
    [[ -f "$overrides" ]] || return 1
    count="$(plutil -convert json -o - "$overrides" 2> /dev/null | jq '[.[] | select(. == true)] | length' 2> /dev/null)" || return 1
    (( ${count:-0} >= 50 ))
}

# Slims a simulator with its own profile, or the one beside these scripts.
slim_simulator() {
    local profile="$IOS_SIM_HOME/profiles/$1.json"
    [[ -f "$profile" ]] || profile="$IOS_SIM_PROFILE"
    simslim on "$1" --profile "$profile" >&2
}

# Memory the Mac can hand out without swapping, in MB: free, inactive and speculative pages. Purgeable pages are left
# out: they are already counted as active or inactive. IOS_SIM_AVAILABLE_MB overrides it for tests. Fails when vm_stat
# cannot be read.
available_memory_mb() {
    [[ -n "${IOS_SIM_AVAILABLE_MB:-}" ]] && { echo "$IOS_SIM_AVAILABLE_MB"; return 0; }
    vm_stat 2> /dev/null | awk '
        /page size of/ { for (i = 1; i <= NF; i++) if ($i ~ /^[0-9]+$/) size = $i }
        /^Pages (free|inactive|speculative):/ { gsub(/\./, "", $NF); pages += $NF }
        END { if (size == 0) exit 1; print int(pages * size / 1048576) }'
}

# Marks a simulator as used now, so it is neither shut down as idle nor given to someone else. Every helper that uses one calls it.
touch_simulator() {
    [[ "$1" =~ $UDID_PATTERN ]] || return 0
    mkdir -p "$SIM_USE" 2> /dev/null && touch "$SIM_USE/$1" 2> /dev/null
    return 0
}

# How many simulators are booted or booting.
booted_count() {
    local rows
    rows="$(simulator_rows)" || return 1
    printf '%s\n' "$rows" | awk -F'\t' '$2 == "Booted" || $2 == "Booting" { n++ } END { print n + 0 }'
}

# Who this agent is: IOS_SIM_OWNER, or the Git directory of the checkout it runs in. One agent per checkout needs
# nothing more; agents that share a checkout each set IOS_SIM_OWNER.
sim_owner() {
    [[ -z "${IOS_SIM_OWNER:-}" ]] || { echo "$IOS_SIM_OWNER"; return 0; }
    git rev-parse --absolute-git-dir 2> /dev/null && return 0
    echo "Not in a Git checkout: run this from the one you work in, or set IOS_SIM_OWNER to a name of your own." >&2
    return 1
}

# The pool, as "<UDID> <iphone|ipad> <name>" lines.
pool_rows() {
    cat "$IOS_SIM_HOME/shared-simulators" "$IOS_SIM_HOME/pool" 2> /dev/null |
        grep -E '^[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12} (iphone|ipad)( |$)' || true
}
in_pool() { pool_rows | cut -d' ' -f1 | grep -qx "$1"; }

# Who holds a simulator, or nothing. A holder whose checkout is gone holds nothing.
sim_holder() {
    local owner
    owner="$(cat "$SIM_RESERVED/$1" 2> /dev/null)" || return 0
    [[ "$owner" != /* || -d "$owner" ]] || return 0
    echo "$owner"
}

describe_holder() {
    local owner
    owner="$(sim_holder "$1")"
    case "$owner" in
        '') echo "not reserved" ;;
        */.git) echo "reserved by checkout $(basename "$(dirname "$owner")")" ;;
        */worktrees/*) echo "reserved by worktree ${owner##*/}" ;;
        *) echo "reserved by $owner" ;;
    esac
}

# The simulators a process outside them is using now: it names the UDID. Processes inside one run from
# CoreSimulator/Devices/. Asking sim-pool.sh or sim-clean.sh about one is not using it, or they would always find it in use.
busy_simulators() {
    ps -axo command= | grep -vE 'CoreSimulator/Devices/|sim-(pool|clean)\.sh' | grep -oE '[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}' | sort -u
}

# Whether nothing has used simulator $1, last booted at $2, for $3 minutes. $4 is busy_simulators' answer.
sim_idle() {
    printf '%s\n' "$4" | grep -qx "$1" && return 1
    (( $(date +%s) - $2 >= $3 * 60 )) || return 1
    [[ -z "$(find "$SIM_USE/$1" "$SIM_RESERVED/$1" -mmin "-$3" 2> /dev/null)" ]]
}

describe_booted() {
    simulator_rows | awk -F'\t' '$2 == "Booted" || $2 == "Booting" { print $1 "\t" $3 }' |
        while IFS="$(printf '\t')" read -r id name; do printf '%s (%s); ' "$name" "$(describe_holder "$id")"; done
}

# Waits, holding the boot slot on descriptor 8, until fewer than IOS_SIM_CAP simulators are booted and free memory has room
# for one more, for at most $1 seconds. Each minute it is full it sweeps idle simulators first.
wait_for_simulator_room() {
    local deadline=$(( $(date +%s) + $1 )) count free why booted next_note=0 swept=0
    while :; do
        count="$(booted_count)" || { echo "Could not read the simulator list, so the number booted is unknown. Not booting." >&2; return 75; }
        free="$(available_memory_mb)" || free=""
        if (( count >= IOS_SIM_CAP )); then
            why="$count of $IOS_SIM_CAP simulators are booted: $(describe_booted)"
        elif [[ -z "$free" ]]; then
            why="Could not read free memory (vm_stat). "
        elif (( free < IOS_SIM_NEED_MB + IOS_SIM_RESERVE_MB )); then
            booted="$(describe_booted)"
            why="Only ${free} MB of memory is free, and a simulator needs ${IOS_SIM_NEED_MB} MB on top of a ${IOS_SIM_RESERVE_MB} MB reserve. Booted: ${booted:-none; }"
        else
            return 0
        fi
        if (( $(date +%s) >= next_note && swept == 0 )); then
            swept=1
            /bin/bash "$SIM_SCRIPTS/sim-sweep.sh" >&2 8>&- || true
            continue
        fi
        if (( $(date +%s) >= deadline )); then
            echo "Still no room for a simulator after $1s. ${why}Try again later." >&2
            return 75
        fi
        if (( $(date +%s) >= next_note )); then
            echo "${why}Waiting." >&2
            next_note=$(( $(date +%s) + 60 ))
            swept=0
        fi
        sleep 10
    done
}
