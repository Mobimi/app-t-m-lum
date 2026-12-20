# v0.4.0 scope decisions — 2026-12-20

User accepted three directions after v0.3.1: Safe Game Mode, a Performance
pack, and a TrollStore-style trust-cache installer. MobileGestalt unlocks were
dropped by the user. After source research, the last two were narrowed as
below.

## Safe Game Mode (kept and built as v0.3.1)

- Scanner bug: the old filter `if hasMap && display == nil { continue }`
  hid every process whose name did not match an installed app's
  `CFBundleExecutable` once the sandbox escape made the name map readable.
  Now every uid-501 process is shown (known system daemon names hidden);
  installed names are labels only, including 31/32-char prefix matching.
- Limit: command 7 `SET_MEMLIMIT_PROPERTIES` sets only the **active** limit;
  inactive stays at the system default (3072 MB on this device), so the
  boost naturally drops when the app is not active.
- Priority: `Auto` resolves to 100 (normal foreground band). Manual choices
  are 100/140 only; the backend rejects priority > 140.
- Headroom guard: for a limit above default, require approx.
  `1536 MB + (target - default)` of free + file-backed + purgeable memory.
  The value is an approximation of XNU's memorystatus available-pages
  formula, not exact kernel accounting.
- Launchd RemoteCall is one-shot: applying closes it; leaving the
  foreground/tab also closes it. Pending closes after an in-flight operation
  are honored in the main-thread completion.
- 4 GB crash report: cause still unconfirmed without a panic log. v0.3.1
  mitigates the main risks but does not guarantee 4096 MB is safe.

## Performance pack — only read-only dashboard shipped

Shipped in v0.4.0 (`PerformanceView.swift`, `perfmon.c`):

- CPU load from `host_processor_info(PROCESSOR_CPU_LOAD_INFO)` tick deltas;
  memory from `host_statistics64(HOST_VM_INFO64)`; thermal state from
  `ProcessInfo.thermalState`; battery from `UIDevice`; Low Power Mode read;
  GPU name / recommended working set / current Metal allocation / unified
  memory from Metal.
- No GPU utilization percentage is claimed: public iOS APIs do not expose
  it. `recommendedMaxWorkingSetSize` is an estimate, not a hard cap.
- Timer runs only while the view is visible (start in `onAppear`, stop in
  `onDisappear`).

Rejected or deferred:

- **CPU priority `setpriority`**: on XNU, `PRIO_DARWIN_PROCESS (4)` invokes
  `do_background_proc()`, which toggles background policy rather than
  setting nice; use of a negative nice with `PRIO_DARWIN_PROCESS` does not
  do what the name suggests. `PRIO_PROCESS` does call `donice()`, but it
  only changes legacy `p_nice` and does not raise the QoS class of game
  threads. `PRIO_DARWIN_GAME_MODE` requires the private
  `com.apple.private.set-game-mode` entitlement. Not shipped.
  Source: `bsd/kern/kern_resource.c`, `bsd/sys/resource_private.h` at
  `xnu-11417.101.15`.
- **Disable analytics/logging daemons**: existing OTA/Screen Time helpers
  in the fork read/write launchd's `disabled.plist` in a non-atomic way and
  can drop keys if the read fails. Benefits are unmeasured and analytics
  daemons are mostly on-demand. Do not add a toggle in this release. If
  revisited later: only candidates such as `com.apple.analyticsd` and
  `com.apple.osanalytics.osanalyticshelper`, never logd/powerd/dasd/
  thermalmonitord/watchdogd; use a backup + atomic write or launchctl
  disable/enable; require a reboot to apply.
- **Low Power Mode switch**: public API is read-only. A private route exists
  via `LowPowerMode.framework` `_PMLowPowerMode` `setPowerMode:fromSource:`
  inside SpringBoard (iOS 17-era PRs), but it is unverified on 18.4.1 and
  may respring SpringBoard. Deferred to a later phase with a tri-state
  control and verification through `ProcessInfo.isLowPowerModeEnabled`.
- **Trust-cache installer / arbitrary entitlements**: not shipped.
  A14 uses PPL; the runtime trust-cache path in XNU is PPL protected and
  loading trust caches requires `com.apple.private.pmap.load-trust-cache`.
  DarkSword provides kernel R/W, not a PPL bypass. The examined
  `Skibidiboi2000/TrollStore-DarkSword` repo has no confirmed A14/18.4.1
  report, writes a 20-byte entry instead of XNU's 22-byte cdhash+type+flags
  entry, does not sort entries, only sets `P_PLATFORM` on the caller, and
  has no persistence or license. It was not copied or used. JIT for IPAs
  that already carry `get-task-allow` is already available through Lara's
  existing JIT Enabler; that is transient and not an entitlement injection.

## References

- XNU 18.4-era source: https://github.com/apple-oss-distributions/xnu/tree/xnu-11417.101.15
- Trust cache on A12–A14 / PPL: Apple Platform Security Guide (pp. 8, 61)
- TrollStore-DarkSword: https://github.com/Skibidiboi2000/TrollStore-DarkSword
- TrollStore official limits: https://github.com/opa334/TrollStore#readme
- Metal recommended working set: https://developer.apple.com/documentation/metal/mtldevice/recommendedmaxworkingsetsize
- Thermal state: https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.property
- Low Power Mode private route reference: https://github.com/saihgupr/remotecompanion/pull/42
