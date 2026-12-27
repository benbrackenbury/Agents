# Setting up a Mac

Install Xcode, then:

```sh
brew install jq xcbeautify cameroncooke/axe/axe mobai-app/tap/simslim
```

A helper that needs a missing tool stops and prints the command for it. simslim is not needed with `IOS_SIM_SLIM=0`.

## Settings

Put this Mac's settings in `~/.config/ios-sim/config`, one `NAME=value` per line. Values are literal: no quotes, and only a leading `~/` is expanded. An environment variable of the same name wins. A helper stops on a value it cannot use.

For example, a Mac with 64 GB of memory might use:

```
IOS_SIM_POOL_SIZE=8
IOS_SIM_CAP=5
IOS_SIM_RESERVE_MB=8192
IOS_SIM_PROFILE=~/.config/ios-sim/profile.json
```

| Name | Default | Meaning |
| --- | --- | --- |
| `IOS_SIM_HOME` | `~/.ios-sim` | Locks, pool, reservations, caches and screenshots |
| `IOS_SIM_OWNER` | the checkout | Who holds a reservation. Set it per agent, not in the config file |
| `IOS_SIM_CAP` | `2` | Most simulators booted at once |
| `IOS_SIM_NEED_MB`, `IOS_SIM_RESERVE_MB` | `1536`, `4096` | Free memory a boot needs, and what must stay free on top |
| `IOS_SIM_WAIT`, `IOS_SIM_BUILD_WAIT` | `1200`, `3600` | Seconds to wait for a simulator or a boot, and for the build slot |
| `IOS_SIM_IDLE_MINUTES` | `10` | How long a reserved simulator sits unused before it may be shut down |
| `IOS_SIM_LEASE_MINUTES` | `30` | How long before it may go to another agent that needs one |
| `IOS_SIM_POOL_SIZE` | `4` | Most simulators in the pool, of all kinds, yours included |
| `IOS_SIM_IPHONE`, `IOS_SIM_IPAD` | `iPhone 17`, `iPad Pro 13-inch (M5)` | Device types it creates |
| `IOS_SIM_SLIM` | `1` | `0` keeps simulators stock |
| `IOS_SIM_PROFILE` | `scripts/simslim-profile.json` | Which services slimming keeps, as `{"name": "mine", "except": ["store", "photos", "icloud", "web"]}` |
| `IOS_SIM_BUILD_ROOT` | none | One folder outside checkouts that `-derivedDataPath` may use |

If the Mac still runs an older copy of these helpers, point `IOS_SIM_HOME` at its folder so that both use the same locks. The older copy ignores reservations, so replace it soon.

## Pool

By default `reserve` creates simulators as they are needed, up to `IOS_SIM_POOL_SIZE` in total, and keeps them.

To put simulators of your own in the pool, for example where each new one needs your approval, list them in `$IOS_SIM_HOME/shared-simulators`, one `<UDID> <iphone|ipad> <name>` per line. While that file exists `reserve` creates nothing, though an agent can still `add` one on purpose. `xcrun simctl list devices` shows the UDIDs.

`reserve` never hands out a simulator that is booted without a reservation, because a person may be using it. `delete` removes only simulators that the scripts created.

## Slimming

The first time a pool simulator boots, [simslim](https://github.com/MobAI-App/simslim) turns off its background services, and they stay off. App Store, push, photo, iCloud, keychain sync and universal link services stay on. Siri, Spotlight, widgets, Contacts, Calendar and HealthKit do not work on a slim simulator.

On an iPhone 17 simulator with iOS 27.2, slimming cut memory from about 3.2 GB to 1.3 GB, and processes from about 230 to 100. Stock varies by boot: an earlier run saw 3.8 to 3.9 GB and about 300 processes. Leaving out `icloud` and `web` saves another 0.1 GB.

- `sim-pool.sh add --keep health,pim` makes a simulator that keeps those categories. The categories are `widgets`, `siri`, `search`, `icloud`, `store`, `pim`, `web`, `family`, `health`, `photos`, `apps`, `messaging`, `connectivity`, `telemetry`, `mdm` and `other`.
- `simslim enable <udid> health` turns a category back on until the simulator is slimmed again, and `simslim off <udid>` undoes all of it.
- `IOS_SIM_PROFILE` names a profile that keeps more, and `IOS_SIM_SLIM=0` in the config file turns slimming off on this Mac.
- A simulator that is already slim keeps the services it has. To apply a changed profile, run `simslim off <udid>`; the next boot slims it again.

## Old simulators

`sim-clean.sh` lists the simulators outside the pool, largest first. It deletes only with `--delete`, and it never asks first:

```sh
sim-clean.sh --unused-days 90            # only ones not used for 90 days
sim-clean.sh --unavailable               # only ones whose iOS version is not installed
sim-clean.sh --delete <UDID> <UDID>      # delete exactly these
sim-clean.sh --unused-days 90 --delete   # delete everything that filter matches
```

It keeps simulators that are in the pool, reserved, booted, or named by a running process. Deleting one erases its apps and data for good. A simulator may still have a use that `sim-clean.sh` can't see, so look at the list before you delete.

## Cleanup on a schedule

`sim-boot.sh` runs `sim-sweep.sh` only when there is no room. To free memory sooner, have launchd run it every 5 minutes, with a `PATH` that has `jq`.
