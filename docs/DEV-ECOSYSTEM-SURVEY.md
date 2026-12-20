# iOS dev / exploit ecosystem survey — 2026-12-20

Mục tiêu: iPhone 12 Pro Max (A14, iPhone13,4), iOS 18.4.1 (22E252).
Phạm vi: các profile được yêu cầu + contributors của
[rooootdev/lara](https://github.com/rooootdev/lara). Đã đọc GitHub metadata,
README và một phần source/commit. **Chưa chạy thử trên thiết bị nào.**

## TL;DR

- [0xjohnnydev](https://github.com/0xjohnnydev) là lab bug-hunting rộng nhất:
  PoC kernel/driver UAF/race (đa số chỉ panic), sandbox escape, hai chain
  DarkSword (LightSaber, Cyanide), app hoàn chỉnh (FilzaSlop), tracker,
  emulator. Cho 18.4.1/A14 đáng chú ý: **LightSaber, Cyanide, FilzaSlop**.
- [khanhduytran0](https://github.com/khanhduytran0) nặng về XNU, private API,
  tweak/UI và boot thứ khác lên iOS. Đa số cần jailbreak/TrollStore hoặc
  version cụ thể. DirtySlide bản iOS mới chỉ có trigger crash; CAPerfHUD cần
  jailbreak/TrollStore.
- [rooootdev](https://github.com/rooootdev) là tác giả Lara: nhiều tool thực
  dụng (respring, LiveContainer, font), PoC n-days; `mond` chỉ cho 26/27.
- [YangJiiii](https://github.com/YangJiiii) là người đóng gói exploit thành
  app hoàn chỉnh: **3105**, EnsWilde, các app dùng bl_sbx/BookRestore.
  Đẹp nhưng thường cần enterprise cert hoặc pairing/VPN, có rủi ro bootloop.
- [lostfnm](https://github.com/lostfnm) làm **hotd0g** và nhiều thư viện file
  system/Mach-O/APFS bằng Rust/Go. [hxhlb](https://github.com/hxhlb) port
  Coruna/DarkSword, làm UI; [neonmodder123](https://github.com/neonmodder123)
  và [lunginspector](https://github.com/lunginspector) đóng góp nhiều cho Lara
  và tool customization.
- **Không có PPL/AMFI/CoreTrust bypass công khai mới cho A14/18.4.1** trong
  các profile này. Phần lớn repo “mới” là PoC cho 26/27 hoặc chỉ DoS/panic.

## 0xjohnnydev — bug hunter + PoC + chain

52 repo. Ba trục: kernel/driver bug PoC, sandbox/file primitives, userland
chains; ngoài ra có emulator/game/tool.

### Trong scope 18.4.1/A14

- [lightsaber](https://github.com/0xjohnnydev/lightsaber) — chain chạy bằng
  JavaScript trong Safari: WebContent RCE → sandbox escape → kernel R/W →
  inject JS vào SpringBoard/mediaplaybackd/thermalmonitord. Dựa trên
  DarkSword, đã bỏ liên lạc malware. Claim iOS 18.4–18.6.2, arm64e A12–A18
  Pro. Chỉ runtime (mất khi respring/reboot), không phải dylib jailbreak.
  Tác giả nói flaky và đã chuyển sang Cyanide.
- [cyanide](https://github.com/0xjohnnydev/cyanide) — tweak runner dạng app
  sideload, trên DarkSword kernel R/W; không gồm WebKit/dyld, sửa SpringBoard
  qua RemoteCall. Hỗ trợ 17.0–18.7.1 và 26.0–26.0.1, loại A19/M5. Cùng giới
  hạn với DarkSword; không còn được maintain.
- [FilzaSlop](https://github.com/0xjohnnydev/FilzaSlop) — fork FilzaJailedDS:
  MobileHouseArrest identity + MobileContainerManager leases → đọc/ghi
  container app/app-group và một số system group. iOS 18, 26, 27 beta 1–4;
  README cảnh báo không phải tính năng nào cũng chạy trên 18/26. Không root,
  không daemon, không inject app khác. Cần ký đúng bundle ID và
  CodeDirectory `com.apple.mobile.MobileHouseArrest` (free cert không ký được).
- [MobileHouseArrest-PoC](https://github.com/0xjohnnydev/MobileHouseArrest-PoC)
  — nền của FilzaSlop: MobileContainerManager tin CodeDirectory identifier
  của caller → class-2/7 container + sandbox extension; còn thử class-13 vào
  MobileGestalt cache. Class-13 thử trên iPhone 11/27 beta 4, fail trên 26 và
  iPhone 16 Pro Max/18 nên chưa thể coi là ổn định cho 18.4.1.
- [WebKit-UAF-ANGLE-OOB-Analysis](https://github.com/0xjohnnydev/WebKit-UAF-ANGLE-OOB-Analysis)
  — phân tích CVE-2025-43529 (DFG JIT UAF) + CVE-2025-14174 (ANGLE OOB),
  test iPhone 11 Pro Max/iOS 26.1. Chỉ mới `addrof`/`fakeobj` verified;
  `read64`/`write64` và ANGLE trigger chưa. Không phải chain hoàn chỉnh.

### Kernel PoC — phần lớn chỉ panic/partial

- [CVE-2026-20637 AppleSEPKeyStore UAF](https://github.com/0xjohnnydev/CVE-2026-20637-AppleSEPKeyStore-UAF)
  — race `IOConnectCallMethod`/`IOServiceClose` → UAF `IOCommandGate`; test
  26.1–26.2, fix ở 26.3/18.7.7.
- [AppleKeyStore-close-UAF](https://github.com/0xjohnnydev/AppleKeyStore-close-UAF)
  — close() async free gate, race với IOConnectCallMethod; test 26.2.1, fix
  26.3 RC; không có CVE.
- [CVE-2026-20687 AppleJPEGDriver UAF](https://github.com/0xjohnnydev/CVE-2026-20687-AppleJPEGDriver-UAF)
  — timeout `startDecoder` để lại stale node → deferred panic khi mở Camera;
  test iPhone 17 Pro Max/iOS 26.3.
- [CVE-2026-28992 IOHIDFamily races](https://github.com/0xjohnnydev/CVE-2026-28992-IOHIDFamily-FastPathUserClient-Race-Conditions)
  — hai race trong `IOHIDEventServiceFastPathUserClient`, từ app sandbox
  không cần entitlement; test A19 Pro/iPad A10X; chỉ panic/AOP panic.
- [SEP-Exhaustion-Kernel-Panic](https://github.com/0xjohnnydev/SEP-Exhaustion-Kernel-Panic)
  — làm cạn SEP mailbox → panic; [CVE-2026-112688-backboardd](https://github.com/0xjohnnydev/CVE-2026-112688-backboardd)
  — stack corruption bị PAC chặn, mới có write-1 primitive.

Các repo sandbox khác: [Geod-MCM-PoC](https://github.com/0xjohnnydev/Geod-MCM-PoC)
(geod class-12 + traversal → MobileGestalt cache),
[InstallCoordination-PoC](https://github.com/0xjohnnydev/InstallCoordination-PoC)
(class-13 + final symlink → installcoordinationd ghi plist),
[CFPrefsZeroFile-PoC](https://github.com/0xjohnnydev/CFPrefsZeroFile-PoC)
(race + symlink → cfprefsd tạo file rỗng root-owned). README ghi
works on 26/27, “should apply to 18” nhưng **chưa test** 18.4.1.

### Khác

- [airlift](https://github.com/0xjohnnydev/airlift) — sandbox escape qua
  AirTraffic/Books sync từ paired Mac, đường ZIP + traversal đưa file ra
  `/var/tmp` rồi đọc lại qua AFC. Chỉ iOS 27.0 build 24A437 (iPhone 18 Pro);
  không cho 18.4.1.
- [cryptsn0w](https://github.com/0xjohnnydev/cryptsn0w) — jailbreak kiểu
  Cryptex/TSS cũ, tác giả nói bug đã vá, chỉ còn source obsolete.
- [AGX-RW-iOS-PoC](https://github.com/0xjohnnydev/AGX-RW-iOS-PoC) /
  [AGX-RW-macOS-PoC](https://github.com/0xjohnnydev/AGX-RW-macOS-PoC) /
  [KextRW](https://github.com/0xjohnnydev/KextRW) — đọc/ghi firmware GPU qua
  ClearSword KRW + AGX; test iPhone 16 Pro Max/18.6.2 và MacBook Neo; không
  phải physical R/W hay SPTM bypass, không port A14.
- [usbliter8-fun](https://github.com/0xjohnnydev/usbliter8-fun) /
  [Liter8](https://github.com/0xjohnnydev/Liter8) — firmware iOS 27 cho
  **iPhone 11 (A13)**, tethered, mất SEP/passcode; không cho A14.
- [Applesauce](https://github.com/0xjohnnydev/Applesauce) — emulator game
  32-bit iPhone (touchHLE/HyperHLE), cần JIT; không phải exploit.
  [ios-research-tracker](https://github.com/0xjohnnydev/ios-research-tracker)
  + n-days — tracker/PoC n-days; không phải công cụ cho máy này.
- Ngoài iOS: `macbox-gdk`/`VIctory` (Xbox GDK trên Apple Silicon),
  `rust-sdl2`/`dynarmic` phục vụ emulator; các IPSW diff.

## khanhduytran0

70 repo; mạnh về XNU, private API, tweak, môi trường chạy khác trên iOS.

- [DirtySlide](https://github.com/khanhduytran0/DirtySlide) — bản macOS là
  LPE 8-byte OOB ở v5 slide walk (CVE-2026-43724); bản iOS mới chỉ trigger
  crash, source không có nhánh root. CVE record nói iOS <18.7.10 thuộc range
  nhưng hiện chưa có exploit hoàn chỉnh cho 18.4.1.
- [CAPerfHUD](https://github.com/khanhduytran0/CAPerfHUD) — bật HUD hiệu năng
  toàn hệ thống iOS 13+, cần jailbreak hoặc TrollStore; mất khi respring.
  Không cài được trên 18.4.1 stock.
- [SparseBox](https://github.com/khanhduytran0/SparseBox) — toolbox on-device
  (SparseRestore, BookRestore, AFC, app/process list, profile list), cần
  pairing file + VPN (SideStore khuyến nghị), Apple Books. Source chặn
  SparseRestore từ 18.2b3; release 2.0 dùng BookRestore “up to 26.2b1”.
  Không phải exploit mới, chưa xác nhận riêng 18.4.1.
- [3uFPSync](https://github.com/khanhduytran0/3uFPSync) — dùng FairPlay creds
  của 3uTools để perma-sign app delisted, không perma-sign IPA tuỳ ý; không
  phải exploit.
- [bl_sbx](https://github.com/khanhduytran0/bl_sbx) — sandbox escape qua
  itunesstored/bookassetd (BookRestore), test iPhone 12/iOS 26.0.1; ghi file
  mobile-owned. Nền của SparseBox, EnsWilde, 3105.
- [TaskPortHaxxApp](https://github.com/khanhduytran0/TaskPortHaxxApp) — PoC
  semi-jailbreak iOS 17.0 bằng CoreTrust/TrollStore (không cần kernel
  exploit); scope 16.7 RC/17.0, không dùng cho 18.4.1.
- UI/private API: [FrontBoardAppLauncher](https://github.com/khanhduytran0/FrontBoardAppLauncher)
  (cần TrollStore), [TrollPad](https://github.com/khanhduytran0/TrollPad)
  (tweak cần JB), [UnrestrictMirroring](https://github.com/khanhduytran0/UnrestrictMirroring)
  (tweak cần JB), [SpringBoardTS](https://github.com/khanhduytran0/SpringBoardTS),
  [MySystemShell](https://github.com/khanhduytran0/MySystemShell),
  [TrollVNC](https://github.com/khanhduytran0/TrollVNC),
  [ANGLEGLKit](https://github.com/khanhduytran0/ANGLEGLKit)
  (thay OpenGLES bằng ANGLE, có thể bỏ cap FPS — phải sửa/ký lại IPA).
- [LiveSimBooter](https://github.com/khanhduytran0/LiveSimBooter),
  [Sim26Booter](https://github.com/khanhduytran0/Sim26Booter) — boot iOS
  Simulator trên iPhone; cần iOS 26/27 hoặc JB; ngoài 18.4.1.
- [Nugget-Mobile](https://github.com/khanhduytran0/Nugget-Mobile) — bản
  on-device của Nugget, cần pairing+WireGuard; README ghi 16.0–18.1b4.
  [TrollStore](https://github.com/khanhduytran0/TrollStore) fork vẫn giới
  hạn 14.0b2–16.6.1, 16.7 RC, 17.0; không hỗ trợ 18.4.1.

## rooootdev

- Ngoài [lara](https://github.com/rooootdev/lara): [blobswap](https://github.com/rooootdev/blobswap)
  (đã phân tích trước), [neospring](https://github.com/rooootdev/neospring)
  (app nạp WKWebView stress để respring; không cần JB/TrollStore), [lcinstall](https://github.com/rooootdev/lcinstall)
  (cài app vào LiveContainer từ Mac), [filzasbx](https://github.com/rooootdev/filzasbx)
  (dylib nhận sandbox token từ exploit khác, không tự sinh token),
  [mond](https://github.com/rooootdev/mond) (sửa MobileGestalt trên 26/27,
  không hỗ trợ ≤26.x theo bảng; rủi ro bootloop).
- [n-days](https://github.com/rooootdev/n-days) hiện chỉ có CVE-2026-43723
  (macOS MediaRemote, cần sudo) và CVE-2026-64718 (Safari Canvas2D DoS),
  không phải chain iOS hữu ích. [poc](https://github.com/rooootdev/poc) là
  trigger ImageIO JPEG XL UAF (CVE-2026-28956; record nói iOS <26.5 bị
  ảnh hưởng) nhưng mới chỉ crash, chưa có chain.
- [evilnotify](https://github.com/rooootdev/evilnotify) dùng CVE-2025-24091,
  đã fix ở 18.3; [patchnotes](https://github.com/rooootdev/patchnotes) là web
  xem security notes. `larafonts`, `lolstore`, `JESSI`, `amongunlock` là phụ
  trợ/fork.

## YangJiiii

16 repo; “product hoá” các primitive của người khác thành app tiện dụng.

- [3105](https://github.com/YangJiiii/3105) — app-data browser, patch manager,
  cleaner, dialer theme/PosterBoard wallpaper. Hỗ trợ 18.0–18.7.1 (có
  18.4.1), 26.0–26.6.1, 27 beta 1–4. Trên iOS 17–18, kernel exploit phải bật
  tay (có thể restart app). **Cần enterprise certificate**; SideStore/
  AltStore/3uTools/LiveContainer không được hỗ trợ theo README.
- [EnsWilde](https://github.com/YangJiiii/EnsWilde) — dùng
  itunesstored/bookassetd (BookRestore) ghi file; tắt tiếng thông báo ghi âm
  cuộc gọi, ảnh nền Wallet, sửa MobileGestalt, nền bàn phím mật khẩu. Source
  ghi range 18.0–26.2.0 (18.4.1 trong range), cần Impactor pairing +
  LocaldevVPN, không JB; có cảnh báo bootloop.
- [Disable-Call-Recording-BookRestore-](https://github.com/YangJiiii/Disable-Call-Recording-BookRestore-)
  — script Python trên PC thay file CallServices bằng âm thanh im lặng;
  [bl_sbx_apple_wallet](https://github.com/YangJiiii/bl_sbx_apple_wallet) —
  GUI Python đổi ảnh nền Apple Wallet qua bl_sbx (18.2–26.1, cần macOS/Linux,
  USB, Find My OFF…; mất khi reboot). Cả hai dùng file-write primitive, không
  phải kernel.
- [blobswap](https://github.com/YangJiiii/blobswap) — fork của rooootdev,
  cần cert có `com.apple.developer.siri` (đã nói trước).
- [CVE-2026-XNU-AIO-KEVENT-UAF](https://github.com/YangJiiii/CVE-2026-XNU-AIO-KEVENT-UAF)
  — PoC kernel UAF/panic do race lio_listio/aio_return/aio_register_kevent
  từ app sandbox; tác giả nói ảnh hưởng ≤26.2, fix 26.3; chưa có LPE.
- `trolllock` chỉ là pack icon cho TrollLock; không phải exploit.

## lostfnm / hxhlb / neonmodder123 / lunginspector

- **lostfnm:** [hotd0g](https://github.com/lostfnm/hotd0g) (sandbox escape
  chính, GPL-3.0, đã nói trước), [lzbitmap-rs](https://github.com/lostfnm/lzbitmap-rs)
  (codec LZBITMAP cho decmpfs — công cụ phân tích), [apfs-forensic](https://github.com/lostfnm/apfs-forensic)
  (APFS reader/auditor), [go-macho](https://github.com/lostfnm/go-macho)
  (Mach-O tooling), [altdaemon](https://github.com/lostfnm/altdaemon) (port
  AltDaemon cho rootless JB). Không có kernel exploit thứ hai.
- **hxhlb (13 commit Lara):** [coruna-ios](https://github.com/hxhlb/coruna-ios)
  chỉ là host/WKWebView cho payload Coruna (iOS 13–17.2.1, không 18.4.1);
  [darksword-kexploit-opa334](https://github.com/hxhlb/darksword-kexploit-opa334)
  bản ObjC khác của DarkSword (cùng bug); [HotCards](https://github.com/hxhlb/HotCards)
  và [AirBeep](https://github.com/hxhlb/AirBeep) là utility file (lần lượt
  sống nhờ hotd0g/AirLift); TVChannels là IPTV; phần lớn còn lại là UI.
- **neonmodder123 (47 commit Lara):** [usbliter8](https://github.com/neonmodder123/usbliter8)
  (A12/A13 SecureROM), thử port DarkSword sang Dopamine, `NeonMenu`,
  `DexLoom` (APK runner), nhiều mod Among Us/PS5 WebKit. Chủ yếu port/mod,
  không tạo exploit mới cho 18.4.1.
- **lunginspector (21 commit Lara):** [Lithium-Shortcut](https://github.com/lunginspector/Lithium-Shortcut)
  — customization bằng MDM profile, cần supervise, iOS 16–18.x?; đã
  unmaintained. [Nugget-Mobile-Revamped](https://github.com/lunginspector/Nugget-Mobile-Revamped)
  dùng SparseRestore tới iOS 18.1.1 (không dùng 18.4.1);
  [ZipDowngrader](https://github.com/lunginspector/ZipDowngrader) là trò April
  Fools, README tự nói “does not actually do anything of use”.
  `SparseTweaks`, `PowerMenuTS` là customization cũ.

## Các contributor còn lại của Lara

API contributors của Lara ghi **684/710 commit** qua 26 tài khoản; API bỏ sót
Forest (4 commit “Fix A14 offsets”, chủ yếu iPad A14), BaconMania (11 commit:
TaskRop/RemoteCall, tăng độ tin cậy kexploit iOS 26), Morpheus/m1337v (11:
LiveContainer VFS/proc state). Danh sách API đầy đủ:

`rooootdev` 417, `jurre54` 86, `neonmodder123` 47, `Pro42good` 25,
`lunginspector` 21, `A11pwnX` 14, `khanhduytran0` 13, `hxhlb` 13,
`Scr-eam` 11, `mrtacoguy01` 5, `XtraCube` 4, `xelahot` 3, `essremodel` 3,
`example123` 3, `account-moved-to-rencupdotdev` 3, `panininis` 2,
`Maxpro131` 2, `TheDiamondSquidy` 2, `danosito` 2, `tryh4rd3rr` 2,
`Baconium` 1, `thongass000` 1, `Kinue72` 1, `Ltsparten88` 1, `badheli` 1,
`alexmutex` 1.

Điểm đáng chú ý:

- **jurre54** — contributor lớn nhất sau roooot: Swift UI, File Manager,
  EditorView, Pocket Poster, LiveContainer support. Không có repo security
  gốc bên ngoài; đa số là UI/feature trong Lara.
- **Pro42good** — CI, ldid, artifact name, issue template/README; repo ngoài
  chủ yếu Android/AlloyOS.
- **A11pwnX** — thêm OTA Update Disabler & Screen Time Disabler (dùng
  RemoteCall sửa launchd/disabled.plist); repo iOS ngoài chủ yếu fork.
- **Scr-eam** — sửa `hide_icon_labels` (gọi selector SpringBoard qua
  RemoteCall, swizzle SBIconView); fork Cyanide.
- **xelahot** — thêm SpringBoard custom rows/columns qua RemoteCall; repo
  ngoài có [MemEdit](https://github.com/xelahot/MemEdit) (memory editor
  runtime, README nói ít nhất iOS 14–18, test 18.3.2, bản non-JB phải chèn
  thư viện rồi sideload IPA), iOS-Mod-Menu-Base, MemEdit không phải exploit
  kernel.
- **Baconium** — [JESSI](https://github.com/Baconium/JESSI) (chạy Minecraft
  server trong app jailed iOS 14+), BaconJIT; API ghi 1 commit merge nhưng
  BaconMania có 11 commit kỹ thuật trong Lara.
- **badheli** — chủ yếu là kho fork/mirror security tool (TrollInstallerX,
  DarkSword-RCE, FilzaJailedDS, ida_kernelcache, libpatchfinder); có 1 commit
  sửa PROC_PID_OFFSET.
- **xelahot, Kinue72, Baconium, A11pwnX, badheli** là những contributor có
  repo iOS đáng chú ý ngoài core; các tên còn lại chủ yếu sửa UI/build/tài
  liệu, offset iPad, asset/versioning hoặc góp 1–5 commit.

## Bản đồ theo tầng (cho máy 18.4.1/A14)

1. **Bootrom/firmware:** usbliter8/Liter8 chỉ A12/A13; không có A14.
2. **WebKit/userland RCE:** LightSaber (18.4–18.6.2) — thật, nhưng kernel
   stage vẫn là DarkSword; Coruna chỉ ≤17.2.1; WebKit UAF/ANGLE mới là
   partial analysis.
3. **Kernel R/W:** DarkSword qua Lara/Cyanide. Các bug mới (CVE-2026-65330
   PAC, CVE-2026-64788 IOGPU UAF, DirtySlide, AIO kevent, AppleSEPKeyStore…)
   mới là PoC/panic; không có chain hoàn chỉnh nào thay thế.
4. **Sandbox/file:** hotd0g/blobswap (cần Siri entitlement), bl_sbx/BookRestore
   (SparseBox, EnsWilde, 3105), MobileHouseArrest (FilzaSlop), AirLift (27),
   các PoC sandbox 26/27. Đây là mảng đang cho ra nhiều app “jailed” nhất.
5. **PPL/AMFI/persistence/full jailbreak:** không có gì mới công khai cho
   A14/18.4.1; Dopamine/TrollStore vẫn giới hạn 17.3.1/17.0 như cũ.

## Đáng xem tiếp

- **3105** nếu có enterprise cert — app-data/quản lý/file/UI rất đầy đủ, có
  chính sách chạy tay kernel exploit trên 17–18; đây là sản phẩm gần nhất
  với hướng “toolbox không jailbreak” của MemoryLab, nhưng không phải memory
  tool.
- **LightSaber/Cyanide** — hai cách triển khai DarkSword ở tầng userland;
  không mở thêm quyền so với Lara, và Cyanide đã ngừng maintain.
- **FilzaSlop** — app-data browser dùng MobileHouseArrest; signing gate khó
  hơn (CodeDirectory identity).
- **hotd0g/blobswap** — chỉ nên xem là file sandbox escape; cần Siri
  entitlement, không giúp được `memorystatus_control`.
- **CAPerfHUD** là ý tưởng performance HUD nhưng cần JB/TrollStore; không có
  đường cài trên 18.4.1 stock.
