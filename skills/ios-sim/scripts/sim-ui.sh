#!/bin/bash
# Drives an app on a simulator: tap, type, swipe, screenshot, read the screen. Run one step per call, or source it in
# bash (not zsh) and call the functions:
#
#   export SIM_BUNDLE=com.example.app
#   sim-ui.sh launch_app
#   sim-ui.sh tap_id composer-input; sim-ui.sh type_text "Hello"; sim-ui.sh shot hello
#   sim-ui.sh soft_keyboard on; sim-ui.sh tap_id composer-input; sim-ui.sh soft_type "hello"; sim-ui.sh shot keyboard-up
#
# It uses SIM_DEVICE (a UDID or name), or else reserves one from the pool (SIM_KIND: iphone or ipad), and boots it through
# sim-boot.sh. Every step exits non-zero when it did not work. Run sim_done when finished: others may be waiting.
if [[ -z "${BASH_VERSION:-}" ]]; then echo "sim-ui.sh is bash: run it as a command instead of sourcing it from another shell." >&2; return 1; fi
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh" || { [[ "${BASH_SOURCE[0]}" == "$0" ]] && exit 64; return 64; }
# A failure stops here: exit when run, return when sourced.
_sim_setup() {
    need_tool axe || return 1
    SIM_DEVICE="${SIM_DEVICE:-$(/bin/bash "$SIM_SCRIPTS/sim-pool.sh" reserve "${SIM_KIND:-iphone}")}"
    [[ -n "$SIM_DEVICE" ]] || return 75
    SIM_DEVICE="$(/bin/bash "$SIM_SCRIPTS/sim-boot.sh" "$SIM_DEVICE")" || return
    SIM_OUT="${SIM_OUT:-$IOS_SIM_HOME/shots/$SIM_DEVICE}"
}
# Shuts the simulator down and gives it back. Without SIM_DEVICE, everything this agent reserved.
sim_done() {
    if [[ -z "${SIM_DEVICE:-}" ]]; then /bin/bash "$SIM_SCRIPTS/sim-pool.sh" free
    elif in_pool "$SIM_DEVICE"; then /bin/bash "$SIM_SCRIPTS/sim-pool.sh" free "$SIM_DEVICE"
    else xcrun simctl shutdown "$SIM_DEVICE" 2> /dev/null || true; fi
}
if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then _sim_setup || return
elif [[ "${1:-}" == sim_done ]]; then sim_done; exit
else _sim_setup || exit; fi
# Every helper names the simulator through sim_udid, which also marks it used for the idle rule.
sim_udid() { touch_simulator "$SIM_DEVICE"; echo "$SIM_DEVICE"; }
# Installs a built .app over any copy already there, keeping its data.
install_app() { xcrun simctl install "$(sim_udid)" "$1"; }
# Removes SIM_BUNDLE and its data, so that the next install starts clean. A pool simulator keeps what the last agent left.
uninstall_app() { _need_bundle && xcrun simctl uninstall "$(sim_udid)" "$SIM_BUNDLE"; }
_need_bundle() { [[ -n "${SIM_BUNDLE:-}" ]] || { echo "Set SIM_BUNDLE to the app's bundle id." >&2; return 2; }; }
# Restarts SIM_BUNDLE; arguments go to the app. Then wait for an element with tap_id rather than sleeping.
launch_app() {
    _need_bundle || return
    xcrun simctl terminate "$(sim_udid)" "$SIM_BUNDLE" 2> /dev/null
    xcrun simctl launch "$SIM_DEVICE" "$SIM_BUNDLE" "$@" > /dev/null
}
shot() { mkdir -p "$SIM_OUT" && xcrun simctl io "$(sim_udid)" screenshot "$SIM_OUT/$1.png" > /dev/null 2>&1 || { echo "Screenshot $1 failed." >&2; return 1; }; echo "$SIM_OUT/$1.png"; }
tap_id() { axe tap --id "$1" --udid "$(sim_udid)" --wait-timeout 8 --post-delay 1 > /dev/null 2>&1 || { echo "MISSING id $1" >&2; return 1; }; }
tap_label() { axe tap --label "$1" --udid "$(sim_udid)" --wait-timeout 8 --post-delay 1 > /dev/null 2>&1 || { echo "MISSING label $1" >&2; return 1; }; }
tap_xy() { axe tap -x "$1" -y "$2" --udid "$(sim_udid)" --post-delay 1 > /dev/null 2>&1; }
# Waits up to 8 seconds for some field to hold the text $1, ignoring case when $2 is given. AXe returns once the keys are
# sent, while iOS may still be inserting them.
_field_holds() {
    local tries
    for tries in {1..16}; do
        sleep 0.5
        screen | TYPED="$1" FOLD="${2:-}" python3 -I -c 'import json, os, sys
fold = str.lower if os.environ["FOLD"] else str
def values(node):
    if isinstance(node, list):
        for child in node: yield from values(child)
    elif isinstance(node, dict):
        yield str(node.get("AXValue") or "")
        yield from values(node.get("children") or [])
sys.exit(0 if any(fold(os.environ["TYPED"]) in fold(value) for value in values(json.load(sys.stdin))) else 1)' 2> /dev/null && return 0
    done
    return 1
}
# Types into the focused field, then checks that some field holds exactly what was typed and says so when none does.
# A simulator can be left with Shift held down: every later key then arrives shifted ("HELLO< WORLD?") and pressing
# Shift again does not release it. It survives relaunching the app. reset_keyboard clears it. A secure field, or text
# that autocorrection rewrites, also reports MISTYPED, since the tree does not hold what was typed.
type_text() {
    printf '%s' "$1" | axe type --stdin --udid "$(sim_udid)" > /dev/null 2>&1
    _field_holds "$1" && return 0
    echo "MISTYPED: no field holds '$1'. If the text arrived shifted, run reset_keyboard and launch the app again." >&2
    return 1
}
# A simulator booted without the Simulator app counts a hardware keyboard as attached, so the on-screen one never
# shows, and a restart attaches it again. `soft_keyboard on` detaches it (`off` attaches it again); run it after each boot. type_text sends hardware key presses; soft_type taps the
# on-screen keys instead: lowercase letters and spaces, with iOS capitalizing as it does for a person.
soft_keyboard() {
    local tool="$IOS_SIM_HOME/cache/sim-keyboard"
    if [[ ! -x "$tool" || "$SIM_SCRIPTS/sim-keyboard.m" -nt "$tool" ]]; then
        mkdir -p "${tool%/*}" && clang -fobjc-arc -framework Foundation -o "$tool" "$SIM_SCRIPTS/sim-keyboard.m" || return 1
    fi
    case "$1" in on) "$tool" "$(sim_udid)" off ;; off) "$tool" "$(sim_udid)" on ;; *) echo "usage: soft_keyboard on|off" >&2; return 2 ;; esac
}
soft_type() {
    # The first keyboard on a new simulator is covered by a tip about sliding to type. Its keys stay in the tree, but
    # taps on them type nothing.
    if screen | grep -q "Speed up your typing"; then axe tap --label Continue --udid "$(sim_udid)" --post-delay 1 > /dev/null 2>&1; fi
    screen | TYPED="$1" UDID="$(sim_udid)" python3 -I -c 'import json, os, subprocess, sys
keys = {}
def walk(node):
    if isinstance(node, list):
        for child in node: walk(child)
    elif isinstance(node, dict):
        label, frame = (node.get("AXLabel") or "").strip().lower(), node.get("frame") or {}
        if (len(label) == 1 or label == "space") and frame.get("width"):
            center = (frame["x"] + frame["width"] / 2, frame["y"] + frame["height"] / 2)
            # The keyboard sits lowest on screen, so a key wins over a button with the same one-letter label.
            if label not in keys or center[1] > keys[label][1]: keys[label] = center
        walk(node.get("children") or [])
tree = json.load(sys.stdin)
walk(tree)
# A hidden keyboard stays in the tree, below the screen.
frames = [node.get("frame") or {} for node in (tree if isinstance(tree, list) else [tree])]
height = max((f.get("y", 0) + f.get("height", 0) for f in frames), default=0)
keys = {label: center for label, center in keys.items() if center[1] < height}
text = os.environ["TYPED"]
missing = sorted({c for c in text if ("space" if c == " " else c.lower()) not in keys})
if missing: sys.exit("NO KEY for " + "".join(missing) + ": run soft_keyboard on and focus a field first.")
for typed, c in enumerate(text):
    x, y = keys["space" if c == " " else c.lower()]
    tap = subprocess.run(["axe", "tap", "-x", str(int(x)), "-y", str(int(y)), "--udid", os.environ["UDID"]], capture_output=True, text=True)
    if tap.returncode != 0: sys.exit("TAP FAILED after " + repr(text[:typed]) + ": " + (tap.stderr or tap.stdout).strip())' || return 1
    _field_holds "$1" ignore-case && return 0
    echo "MISTYPED: no field holds '$1'. Take a screenshot: something may cover the keyboard." >&2
    return 1
}
# Restarts the simulator, which is the only thing that releases a stuck Shift key. The app has to be launched again after it.
reset_keyboard() { xcrun simctl shutdown "$SIM_DEVICE"; /bin/bash "$SIM_SCRIPTS/sim-boot.sh" "$SIM_DEVICE" > /dev/null; }
# Keep swipes in the middle of the screen. A swipe that starts near the bottom edge sends the app to the home screen.
swipe() { axe swipe --start-x "$1" --start-y "$2" --end-x "$3" --end-y "$4" --duration 0.4 --udid "$(sim_udid)" > /dev/null 2>&1 && sleep 1.5; }
screen() { axe describe-ui --udid "$(sim_udid)" 2>/dev/null; }
# Scrolls up the screen until the element with this accessibility id is visible (at most 10 swipes).
scroll_to() { axe swipe --start-x 200 --start-y 600 --end-x 200 --end-y 300 --duration 0.4 --until-id "$1" --udid "$(sim_udid)" > /dev/null 2>&1 || { echo "MISSING id $1" >&2; return 1; }; }
# Switches the simulator to the dark or light theme, so a visual change is checked in both.
appearance() { axe settings set --appearance "$1" --udid "$(sim_udid)" > /dev/null 2>&1 || { echo "appearance $1 failed" >&2; return 1; }; }
app_alive() {
    _need_bundle || return
    xcrun simctl spawn "$(sim_udid)" launchctl list 2> /dev/null | grep -F "$SIM_BUNDLE"
}
# Opens a link or a deep link.
open_url() { xcrun simctl openurl "$(sim_udid)" "$1"; }
# Grants SIM_BUNDLE a permission before the app asks, such as camera, photos or location.
grant() { _need_bundle && xcrun simctl privacy "$(sim_udid)" grant "$1" "$SIM_BUNDLE"; }
# Delivers a push notification to SIM_BUNDLE from an APNs payload file.
push() { _need_bundle && xcrun simctl push "$(sim_udid)" "$SIM_BUNDLE" "$1"; }
# Prints what an executable, such as MyApp, logged in the last few minutes (default 5).
app_logs() { xcrun simctl spawn "$(sim_udid)" log show --style compact --last "${2:-5}m" --predicate "process == \"$1\""; }
# Lists the Mac's crash reports for an executable name, such as MyApp. Compare before and after a run.
crash_reports() { find "$HOME/Library/Logs/DiagnosticReports" -name "$1*" 2> /dev/null | sort; }

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    case "${1:-}" in
        install_app | uninstall_app | open_url | grant | push | app_logs | launch_app | shot | tap_id | tap_label | tap_xy | type_text | soft_keyboard | soft_type | reset_keyboard | \
            swipe | screen | scroll_to | appearance | app_alive | crash_reports | sim_udid) "$@" ;;
        *) echo "Unknown step: ${1:-}" >&2; exit 2 ;;
    esac
fi
