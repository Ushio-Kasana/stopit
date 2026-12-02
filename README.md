# STOPit

**A native macOS menu-bar app that keeps Apple's chatty background services killed while you work or sleep.**

STOPit is a small SwiftUI app with one control: **Off**, **Stop all**, or
**Custom**. In Custom every switch means *keep this service stopped*, grouped the
way people think about them — so blocking "Dictation & voice typing" takes its
speech models with it instead of silently depending on a daemon you turned off
somewhere else.

It is **not** AWDL Control: that tool switches off the AirDrop/AirPlay radio. STOPit
works at the process level — it finds the background services that eat CPU, disk
and GPU while you are using the Mac, sends them `SIGTERM`, escalates to `SIGKILL`
if they ignore it, and repeats on a timer because macOS relaunches most of them.

```
┌──────────────────────────────────────────────────────────────┐
│  ⚡ STOPit                      [ Off | Stop all | Custom ]  │
│  Keep Apple background services stopped                      │
├──────────────────────────────────────────────────────────────┤
│  Status                ● Stopping 5 services                 │
│  18 processes kept stopped, re-checked every 10s     147     │
│  [On power adapter] [18 processes]       restarts stopped    │
├──────────────────────────────────────────────────────────────┤
│  When                                                        │
│  Runs   [ Always | Overnight ]   11:00 PM → 7:00 AM          │
│  ☑ Only while charging             check every 10s           │
├──────────────────────────────────────────────────────────────┤
│  What to stop                            5 of 10 stopped     │
│  Switch a service on to keep it from running.                │
│                                                              │
│  [●] Spotlight indexing                            42×       │
│      Crawls files and app content…              restarts     │
│      Search gets slower until the index catches up.          │
│  [○] Dictation & voice typing                    Allowed     │
│  [●] Siri & suggestions                            9×        │
└──────────────────────────────────────────────────────────────┘
```

## Install

Requires macOS 14 or newer and Xcode Command Line Tools (Swift 6).

```bash
git clone https://github.com/Ushio-Kasana/stopit.git
cd stopit
make app          # builds build/STOPit.app
make run          # opens it
# optional: copy it to ~/Applications and keep it there
make install
```

For development:

```bash
swift build
swift run          # menu-bar app, no bundle
swift test
```

`swift run` works for everything except *Launch at login*, which needs a real
bundle with a bundle identifier. `make install` puts the bundle in
`~/Applications`; drag it to `/Applications` if you prefer.

## Using it

1. Pick a mode in the window header or the menu-bar panel:
   - **Off** — everything is allowed to run; STOPit only watches.
   - **Stop all** — every service STOPit is allowed to stop is kept stopped.
   - **Custom** — switch on exactly what you do not want running.
2. In Custom, **a switch that is on means that service will not run.** Off means
   it is allowed to run, together with everything it needs. This is why dictation
   has its own switch: it owns the speech-recognition processes, so you can stop
   Siri without losing voice typing.
3. Optionally limit *when*: **Always**, or **Overnight** with a window that may
   cross midnight, plus **Only while charging** (the default).
4. Leave it running. Every row counts the times macOS started that service again
   and STOPit stopped it (`42× restarts`), so you can see it working instead of
   taking it on faith.

Settings persist in `UserDefaults` under `stopit.settings.v2`; v1 settings are
migrated automatically.

## What gets stopped

| Switch | Processes it keeps stopped |
| --- | --- |
| Spotlight indexing | `mdworker`, `mdworker_shared`, `mdworker_shortcuts`, `mdbulkimport`, `spotlightknowledged`, `corespotlightd` |
| Siri & suggestions | `siriactionsd`, `assistantd`, `assistant_cdmd`, `siriknowledged`, `siriinferenced`, `speechmaintenanced` |
| Dictation & voice typing | `DictationIM`, `corespeechd`, `localspeechrecognition`, `com.apple.siri.embeddedspeech` |
| Photos & media analysis | `photoanalysisd`, `mediaanalysisd`, `VTDecoderXPCService`, `photolibraryd`, `cloudphotod` |
| iCloud & cloud sync | `bird`, `cloudd`, `itunescloudd`, `nsurlsessiond`, `CloudDocs` file provider |
| Telemetry & ads | `analyticsd`, `audioanalyticsd`, `inputanalyticsd`, `cloudtelemetryd`, `adprivacyd`, `adid`, diagnostics |
| Apple Intelligence | `generativeexperiencesd`, `modelcatalogd`, `intelligenceplatformd`, `privatecloudcomputed`, `knowledge-agent` |
| Xcode indexing | `SourceKitService`, `com.apple.dt.SKAgent` |
| Shader & model compilers | `MTLCompilerService`, `ANECompilerService` |
| App Store agents | `appstoreagent`, `commerce` |

The mapping lives in
[`Sources/StopItCore/ServiceFeature.swift`](Sources/StopItCore/ServiceFeature.swift),
with the underlying processes in
[`Sources/StopItCore/ServiceCatalog.swift`](Sources/StopItCore/ServiceCatalog.swift).
Rule matching is by executable basename, case-insensitive, so it survives
process-path changes between macOS releases.

### Not every service can be stopped

Some services run as `root` (`mds`, `mds_stores`, `fileproviderd`) or as a system
account such as `_spotlight` (some `mdworker_shared` instances). STOPit lists
them, marks them **system**, and reports them in the Activity card when it sees
one, but it never signals them: an unprivileged app has no business killing
system daemons. Many indexing workers do run as you, and those are the ones it
stops.

## Safety model

STOPit is intentionally conservative:

- **Only your own processes.** It compares each process's owner uid from the
  kernel process list with yours, and re-checks with `proc_pidinfo` right before
  signalling. Root and system-account processes are never touched.
- **Never itself or its parent.** PID 1, its own PID and its parent PID are
  refused.
- **A denylist of system-critical names** (`launchd`, `WindowServer`,
  `loginwindow`, `coreaudiod`, `securityd`, `Dock`, `Finder`, …) is applied even
  if a rule accidentally lists one.
- **`SIGTERM` first**, `SIGKILL` only after a short grace period.
- **Nothing runs when the app is not running.** No daemon, no helper, no launchd
  job of its own. Quitting STOPit instantly ends all enforcement.
- **No network, no telemetry, no analytics of its own**, no third-party
  dependencies.

Blocking a group pauses the capability behind it. Each feature says so in the UI
in orange, e.g. iCloud Drive sync, dictation, Xcode completion, automatic App
Store updates.

## How it works

- `ProcessScanner` enumerates processes with `sysctl(KERN_PROC_ALL)`, which gives
  pid and owner uid for every process including root-owned ones, then resolves
  names with `proc_pidpath` — no `ps` subprocess, no shell.
- `Enforcer` ticks once a second, reads the power source through IOKit, asks
  `EnforcementPolicy` whether it may enforce (enabled → paused → schedule →
  power), and runs `Sweeper` on the configured interval.
- `Sweeper` builds a lookup of executable name → rule, kills matching processes
  owned by you, and reports root-owned matches instead of killing them.
- Killing happens on a background task; UI state is published on the main actor.
- macOS relaunches most of these jobs via launchd, which is exactly why the
  sweep repeats instead of acting once.

## When it feels slower with the guard on

Killing a background service is not free. If macOS relaunches it instantly, each
restart repeats expensive setup work (reopening the Photos database, restarting
a Spotlight index shard, reloading speech models). Fighting that loop makes the
Mac **slower** than leaving the service alone.

STOPit now handles that explicitly:

- **Flap cooldown.** A service that is stopped 5 times within a minute is left
alone for 3 minutes, and its row shows `backoff`. The Activity log says why.
- **Cheap sweeps.** Only processes whose short kernel name could match a rule get
  their executable path resolved, so a sweep is a few syscalls instead of one per
  process. Measured on a 513-process Mac: 1.76 ms per filtered sweep versus
  4.87 ms when every path was resolved. At the default 10 s interval that is well
  under 0.05% CPU.
- **Restart counters.** Every service row counts how many times macOS started it
  again and STOPit stopped it (`42× restarts`), so the guard's effect is visible
  instead of guessed.
- **Staggered kills.** Signals are spaced out instead of fired in a burst.

Two things STOPit does **not** do, which explains most "it isn't working"
moments:

- It does not kill root or system-account processes, so `mds`, `mds_stores` and
  `_spotlight`-owned workers keep running.
- It cannot keep an on-demand service down. `Siri`, Spotlight search, dictation
  and friends are XPC services that launchd starts the moment you use them; kill
  them and they come right back. STOPit stops the *background* work, not the
  feature you just invoked.

If the Mac is slow while STOPit is **off**, STOPit is not the cause. Check
Activity Monitor's CPU tab sorted by `% CPU` — the usual suspects are a stuck
`BackgroundShortcutRunner`/`siriactionsd` (a Shortcuts automation), window
compositing, or a busy browser/compositor helper. STOPit only ever lists and
stops the Apple processes in its catalog.

## Limitations

- **Root-owned services stay up.** See above.
- **launchd may restart something right after a kill**; the next sweep kills it
  again. A service that is part of a protected launchd job (`mds`) simply can't
  be kept down without admin tools, and STOPit doesn't pretend otherwise.
- **Energy impact is not zero**: STOPit wakes once a second while armed and
  spawns short-lived scans. On battery, use the schedule + charging condition.
- **No SIP/TCC/configuration-profile changes**, no files touched, nothing
  installed outside its own bundle.
- **Not notarized.** Local builds are ad-hoc signed; downloaded copies will trip
  Gatekeeper.

## Repository

Source lives at <https://github.com/Ushio-Kasana/stopit>. Day-to-day commands:

```bash
make test          # unit + end-to-end kill test
make app           # rebuild build/STOPit.app
git push           # origin is already configured
```

The bundle identifier is `dev.stopit.app`; change it in `Resources/Info.plist`
if you fork and ship your own builds.

## License

MIT — see [LICENSE](LICENSE). Use at your own risk: this software terminates
processes. It is not affiliated with Apple.
