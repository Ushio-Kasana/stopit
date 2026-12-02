# STOPit

**A native macOS menu-bar app that keeps Apple's chatty background services killed while you work or sleep.**

STOPit is a small SwiftUI app with a big red switch. Pick the services you do not
want running (Spotlight indexing, Siri and speech recognition, photo analysis,
iCloud sync, telemetry, Xcode indexers, App Store agents…), choose *when* they
may be stopped, and STOPit keeps stopping them until you turn it off.

It is **not** AWDL Control: that tool switches off the AirDrop/AirPlay radio. STOPit
works at the process level — it finds the background services that eat CPU, disk
and GPU while you are using the Mac, sends them `SIGTERM`, escalates to `SIGKILL`
if they ignore it, and repeats on a timer because macOS relaunches most of them.

```
┌─────────────────────────────────────────────────────────────┐
│  ⚡ STOPit                                    [ ARMED ]      │
│  Background service guard for macOS                          │
├─────────────────────────────────────────────────────────────┤
│  Status                          ● Guarding — inside window  │
│  Stopping 17 armed services every 4s…              412       │
│  [On power adapter] [17 armed] [sweeping]     stops session  │
├─────────────────────────────────────────────────────────────┤
│  When to run                                                 │
│  Mode    [ Always | Schedule ]                               │
│  Window  11:00 PM → 7:00 AM                                  │
│  Power   Only while charging                                 │
│  Sweep   re-check every 4 seconds                            │
├─────────────────────────────────────────────────────────────┤
│  Services                                  17 of 26         │
│  [Overnight] [Everything safe] [None]                        │
│  SPOTLIGHT & INDEXING                                        │
│   ☑ Spotlight index workers        mdworker      live        │
│   ☑ Spotlight bulk import          mdbulkimport              │
│   ☐ Spotlight metadata server      mds           root        │
├─────────────────────────────────────────────────────────────┤
│  Activity                                                    │
│   ✕ mdworker_shared   pid 2413        stopped                │
└─────────────────────────────────────────────────────────────┘
```

## Install

Requires macOS 14 or newer and Xcode Command Line Tools (Swift 6).

```bash
git clone https://github.com/<you>/stopit.git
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

1. Flip **Guard** on.
2. Choose a mode:
   - **Always** — enforce whenever the guard is on.
   - **Schedule** — enforce only inside a daily window. Windows that cross
     midnight (23:00 → 07:00) are handled, which is the overnight case.
3. Choose **Power**: *Only while charging* is the default, so the app does its
   aggressive work while the Mac is plugged in. On a desktop Mac this is always
   satisfied.
4. Pick services with the presets:
   - **Overnight** — indexing, Siri/speech, photo & media analysis, iCloud
     sync, analytics and ad services.
   - **Everything safe** — everything STOPit is allowed to signal, including
     developer tooling, App Store agents and Apple Intelligence.
   - **None** — clear all rules.
5. Leave it running. The menu-bar panel shows status, a one-hour pause, and a
   quit button.

Settings persist in `UserDefaults` under `stopit.settings.v1`, so the guard,
window, power condition and rule selection survive relaunches.

## What gets stopped

| Category | Services (executable names) |
| --- | --- |
| Spotlight & indexing | `mdworker`, `mdworker_shared`, `mdworker_shortcuts`, `mdbulkimport`, `spotlightknowledged`, `corespotlightd` |
| Siri & speech | `siriactionsd`, `assistantd`, `assistant_cdmd`, `siriknowledged`, `siriinferenced`, `corespeechd`, `localspeechrecognition`, `speechmaintenanced` |
| Photos & media | `photoanalysisd`, `mediaanalysisd`, `VTDecoderXPCService`, `photolibraryd`, `cloudphotod` |
| iCloud & cloud sync | `bird`, `cloudd`, `itunescloudd`, `nsurlsessiond`, `CloudDocs` file provider |
| Apple Intelligence | `generativeexperiencesd`, `modelcatalogd`, `intelligenceplatformd`, `privatecloudcomputed`, `knowledge-agent` |
| Telemetry & ads | `analyticsd`, `audioanalyticsd`, `inputanalyticsd`, `cloudtelemetryd`, `adprivacyd`, `adid` |
| Developer tooling | `SourceKitService`, `MTLCompilerService`, `ANECompilerService` |
| App Store | `appstoreagent`, `commerce` |

The full, editable list lives in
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

Killing a service means the feature it powers pauses. Each rule documents that
in the UI (`caution`), e.g. iCloud Drive sync, dictation, Xcode completion,
automatic App Store updates.

## How it works

- `ProcessScanner` enumerates processes with `proc_listallpids`, `proc_pidpath`
  and `proc_pidinfo` — no `ps` subprocess, no shell.
- `Enforcer` ticks once a second, reads the power source through IOKit, asks
  `EnforcementPolicy` whether it may enforce (enabled → paused → schedule →
  power), and runs `Sweeper` on the configured interval.
- `Sweeper` builds a lookup of executable name → rule, kills matching processes
  owned by you, and reports root-owned matches instead of killing them.
- Killing happens on a background task; UI state is published on the main actor.
- macOS relaunches most of these jobs via launchd, which is exactly why the
  sweep repeats instead of acting once.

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

## Publishing to GitHub

The repo is ready to push (git is initialised and the first commit is in place):

```bash
# with GitHub CLI
gh repo create stopit --public --source=. --remote=origin --push

# or manually
git remote add origin git@github.com:<you>/stopit.git
git push -u origin main
```

Before publishing, replace `<you>` in the clone URL above and check the bundle
identifier in `Resources/Info.plist` (`dev.stopit.app`).

## License

MIT — see [LICENSE](LICENSE). Use at your own risk: this software terminates
processes. It is not affiliated with Apple.
