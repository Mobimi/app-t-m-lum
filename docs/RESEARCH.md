# Research notes — 2026-12-19

## Target

- iPhone 12 Pro Max (`iPhone13,4`), A14, iOS 18.4.1 build `22E252`.
- Goal: an IPA that behaves like a non-jailbroken customization tool, with
  virtual-RAM/swap and jetsam modifications for games.

## Kernel exploit / jailbreak

- **DarkSword** is an iOS exploit chain (WebKit RCE → kernel → post-exploit)
  targeting iOS 18.4–18.7. Apple patched the kernel issue as
  **CVE-2025-43520** in iOS/iPadOS 18.7.2 and 26.1.
  - Apple security notes: https://support.apple.com/en-us/125633
  - Google TAG write-up: https://cloud.google.com/blog/topics/threat-intelligence/darksword-ios-exploit-chain
  - Leaked WebKit chain: https://github.com/htimesnine/DarkSword-RCE
  - Kernel exploit reimplementation: https://github.com/opa334/darksword-kexploit
- **Lara** turns that kernel read/write primitive into a sideloadable toolbox.
  Its README lists iOS 17.0–18.7.1 and 26.0.x support (excluding M5/A19 MIE
  devices), so 18.4.1 on A14 is inside the supported range.
  - https://github.com/rooootdev/lara
  - Issue #21 log shows a successful DarkSword exploit on iPhone 14 / 18.4.1
    (A15): https://github.com/rooootdev/lara/issues/21
- There is **no confirmed full jailbreak** for A14 on 18.4.1. Dopamine 3.x
  supports A12/A13 up to 18.7.1, but an A14 is limited to 17.3.1; palera1n is
  A8–A11 only.
- **TrollStore** latest official release 2.1.1 (2026-04-01) still supports
  only 14.0 beta 2–16.6.1, 16.7 RC, and 17.0. Its README says 17.0.1+ will
  never be supported unless another CoreTrust bug is found. Updating
  TrollStore cannot help on 18.4.1.
  - https://github.com/opa334/TrollStore
  - https://ios.cfw.guide/installing-trollstore/
- An unverified fork (`Skibidiboi2000/TrollStore-DarkSword`) claims unsigned
  IPA install support on 17.0–26.x using DarkSword trust-cache patching.
  There is no independent A14/18.4.1 report and its open issue reports
  exploit stalls; it is not used here.

## Swap / memory facts

Apple's XNU source is the authoritative reference used for the memory logic:
https://github.com/apple-oss-distributions/xnu (iOS 18.4-era tag
`xnu-11417.101.15` used for header/ABI checks).

- `doc/vm/freezer.md`: the iOS freezer is "a limited form of swap on
  embedded"; it compresses and swaps dirty memory of **suspended** apps to
  a swap file. It is not a general foreground RAM expansion and already runs
  automatically.
- `doc/vm/memorystatus.md` and `bsd/kern/kern_memorystatus.c`: app swap is
  controlled by the boot/device-tree property `kern.swap_all_apps`
  (sysctl `kern.memorystatus_swap_all_apps`, read-only at runtime). The docs
  describe more aggressive freezing on "M1 and later iPads" when enabled.
- The actual iPhone 12 Pro Max 18.4.1 firmware
  (`iPhone13,4_18.4.1_22E252_Restore.ipsw`, DeviceTree `d54pap`) contains
  `kern.max_task_pmem = 3072` and `kern.entitled_max_task_pmem = 4096` (MB)
  and no `kern.swap_all_apps` property. The default Jetsam cap is therefore
  3072 MB, the nominal entitled cap 4096 MB, and full app swap is disabled.
  This also means the app's Memory slider should cap at 4096 MB.
- `memorystatus_control()` commands (XNU 11417 `bsd/sys/kern_memorystatus.h`):
  - command 6 `SET_JETSAM_TASK_LIMIT`: pid + limit MB (0 = default), fatal,
    sets active and inactive limits;
  - command 7/8 set/get full memlimit properties;
  - command 2 `SET_PRIORITY_PROPERTIES`: `memorystatus_priority_properties_t`
    (`int32 priority; uint64 user_data`);
  - command 25 `MARK_PROCESS_COALITION_SWAPPABLE`: only succeeds when
    `memorystatus_swap_all_apps` is enabled; command 26 reads it.
- `memorystatus_control()` requires root or
  `com.apple.private.memorystatus`, and the MAC hook
  `proc_check_memorystatus_control` is implemented by the Sandbox with the
  operation `system-memorystatus-control`. Sandbox hook lists and iOS
  SpringBoard profile dumps show the default is `(deny
  system-memorystatus-control)` with only a short allowlist of read/freezing
  commands. Changing the app's own uid to 0 therefore does **not** make
  `SET_JETSAM_TASK_LIMIT` allowed: the sandbox check still runs.
- Copying launchd's `ucred.cr_label` into our ucred would also be unsafe:
  XNU declares that pointer as `OS_PTRAUTH_SIGNED_PTR_AUTH_NULL`, and that
  macro uses address diversity 1, so a raw pointer signed for launchd's
  ucred field is not valid at our ucred field (kernel PAC failure).
- The working route is a remote call in `launchd`: launchd is root and
  unsandboxed. Lara's RemoteCall has explicit `launchd` handling
  (`initRemoteCallForProcess`, `targetSuccessThreadCount = 8`), and the
  third-party DarkForge project targets PID 1 by default and documents that
  `memorystatus_control` works from launchd after failing from non-root
  processes such as SpringBoard.
- `lara/kexploit/memctl.m` implements that backend: it creates
  `RemoteCall(process: "launchd")`, resolves `memorystatus_control`/`malloc`,
  allocates a small buffer in launchd for buffer-taking commands, calls the
  syscall through the RemoteCall stable thread, and verifies the result.
  There is no uid patch and no MAC-label copy. RemoteCall returns 0 both on
  success and timeout for some calls, so results are validated with a
  sentinel buffer and a follow-up `GET_MEMLIMIT_PROPERTIES`.

## What the Memory tab intentionally does not do

- It does not toggle `memorystatus_swap_all_apps` at runtime. That variable
  controls boot-time thresholds and swap policy; flipping it on a device where
  the device tree did not enable it is undocumented and can panic/corrupt
  memory management.
- It does not claim to add RAM. `logs`/UI wording describes the jetsam
  limit and priority override, and swap support is shown from the actual
  kernel probe.
- It does not change system-wide jetsam property plists or inject code into
  another app.

## Verified vs unverified

- Verified here: source compatibility with the code in this repo, CI build
  and IPA packaging.
- Unverified: running the fork on a real iPhone 12 Pro Max / 18.4.1 is still
  required to validate RemoteCall initialization on launchd, exact
  `memorystatus_control` return values, priority application, and app-swap
  probe result.
