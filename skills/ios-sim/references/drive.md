# Driving an app

## Steps

`sim-ui.sh <step>` runs one step on the simulator you hold, reserving and booting one first if needed. `SIM_KIND=ipad` asks for an iPad, and `SIM_DEVICE` names a simulator yourself. To run many, source it in bash and call the steps as functions. It does not work sourced from zsh.

| Step | What it does |
| --- | --- |
| `install_app <path.app>` | Installs a build, keeping the data of a copy already there |
| `uninstall_app` | Removes `SIM_BUNDLE` and its data |
| `launch_app [args]` | Restarts `SIM_BUNDLE`. Follow it with a `tap_id`, which waits for its element |
| `tap_id <id>`, `tap_label <label>` | Waits up to 8 seconds for the element, then taps it |
| `tap_xy <x> <y>`, `swipe <x1> <y1> <x2> <y2>` | Acts on coordinates. Start swipes mid-screen: one from the bottom edge goes to the home screen |
| `scroll_to <id>` | Swipes up until the element shows, at most 10 times |
| `type_text <text>` | Types with hardware key presses, then checks that a field holds the text |
| `soft_keyboard on`, `soft_type <text>` | Shows the on-screen keyboard; taps its keys, then checks that a field holds the text |
| `reset_keyboard` | Restarts the simulator to release a stuck Shift key. Launch the app again after it |
| `screen` | Prints the accessibility tree as JSON |
| `shot <name>` | Saves a screenshot in `SIM_OUT` (default `$IOS_SIM_HOME/shots/<UDID>`) and prints its path |
| `appearance dark`, `appearance light` | Switches the theme |
| `open_url <url>` | Opens a link or deep link |
| `grant <service>` | Grants `SIM_BUNDLE` a permission, such as `camera`, `photos` or `location` |
| `push <payload.json>` | Delivers a push notification to `SIM_BUNDLE` |
| `app_logs <executable> [minutes]` | Prints what the app logged, by default in the last 5 minutes |
| `app_alive`, `crash_reports <executable>` | Shows whether the app runs, and lists the Mac's crash reports for it |
| `sim_done` | Shuts the simulator down and frees it |

## On-screen keyboard

A simulator booted without the Simulator app counts a hardware keyboard as attached, so the on-screen one never shows and a layout bug behind it stays hidden. After each boot run `soft_keyboard on`, focus the field, then `soft_type "lowercase words"`. It taps letters and spaces only. Check that the keyboard is in the screenshot.

Both typing steps report `MISTYPED` for a secure field and for text that autocorrection rewrites, because the tree does not hold what was typed.

## AXe directly

For what the steps do not cover, call `axe` yourself.

- **Compact screen, checked actions.** `axe describe-ui --agent --view navigation --udid "$UDID"` prints rows such as `e123|tap|button|Settings|` and a `snapshotId` valid for about a minute. Then `axe tap --agent --snapshot-id <id> --ref e123 --udid "$UDID"`, or `axe type 'text' --agent --focus --snapshot-id <id> --ref <ref> --udid "$UDID"`. AXe refuses an action whose target changed. Use it when an element has no accessibility id.
- **Errors to branch on.** `axe --output json tap …`, with the option before the subcommand, returns a typed `error.code` such as `elementNotFound`.
- **Settings.** `axe settings set --text-size <size>` checks Dynamic Type, and `settings show` prints the current ones. Put back what you change.
- **Gestures.** `tap --hold 1`, `tap --count 2`, `gesture pinch` and `drag --hold`. `axe <command> --help` lists the options.
- **Wait, don't sleep.** Add `--wait-timeout 8` to a tap, and `--until-id <id>` to a swipe.
