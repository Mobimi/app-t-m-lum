# MemoryLab

**Lara fork cho iPhone 12 Pro Max (A14) — iOS 18.4.1 — tập trung vào jetsam / memory limit.**

MemoryLab là một app sideload dùng kernel read/write của DarkSword (không phải jailbreak). Ngoài các tính năng của Lara, bản này thêm tab **Memory** để tăng/hạ jetsam limit, đổi jetsam priority và dò app swap nếu kernel hỗ trợ.

> Đã build thành công bằng GitHub Actions. **Chưa được test trên thiết bị thật** trong quá trình làm repo này; hãy đọc phần Rủi ro trước khi cài.

## Thiết bị mục tiêu

| Mục | Giá trị |
|---|---|
| Device | iPhone 12 Pro Max (`iPhone13,4`) |
| Chip | A14 |
| iOS | 18.4.1 (`22E252`) |
| Exploit | DarkSword / CVE-2025-43520, kernel R/W |
| Jailbreak | Không |
| TrollStore | Không hỗ trợ 18.4.1 |

## Có gì trong bản này

- Source Lara hiện tại (bản 0.2-era, commit `879e3fa`): DarkSword K/R, VFS, sandbox escape, tweaks, file manager, RemoteCall.
- Tab **Memory** mới (v0.3.1, giữ nguyên trong v0.4.0):
  - liệt kê app đang chạy uid 501 kể cả khi tên process không khớp `CFBundleExecutable`; tên app chỉ là nhãn, có prefix matching; ẩn daemon hệ thống;
  - đặt **active** Jetsam limit, giữ inactive ở mặc định 3072 MB; reset về mặc định;
  - **Auto priority** mặc định 100; option thủ công duy nhất là 140; backend từ chối priority > 140;
  - đọc limit hiện tại của app;
  - chặn tăng limit nếu available memory không đủ headroom (1536 MB reserve + phần tăng);
  - launchd session one-shot: Apply xong tự đóng; rời foreground hoặc rời tab Memory cũng đóng;
  - dò `kern.memorystatus_swap_all_apps`; chỉ hiện nút “mark swappable” khi kernel thực sự bật app swap.
- `memctl.m`: mở một RemoteCall stable thread bên trong `launchd` rồi gọi private syscall `memorystatus_control` từ đó. Cách này cần thiết vì sandbox của app chặn operation `system-memorystatus-control` kể cả khi uid app là 0.
- Tab **Performance** mới (v0.4.0): dashboard chỉ đọc, không cần exploit — CPU load, RAM available (approx.) / wired / compressed, thermal state, battery, Low Power Mode status, GPU name, Metal working set và allocation.

### Không làm trong v0.4.0

- **CPU priority bằng `setpriority`**: `PRIO_DARWIN_PROCESS` chỉ tắt background policy, không đặt nice; `PRIO_PROCESS` chỉ đổi `p_nice` legacy và không nâng QoS class của thread game. Không ship tính năng giả.
- **Tắt daemon analytics/logging**: helper plist hiện có không atomic/không backup đầy đủ, và chưa chứng minh tiết kiệm đáng kể. Không thêm toggle rủi ro.
- **Toggle Low Power Mode**: chỉ có route private `_PMLowPowerMode` qua SpringBoard RemoteCall, chưa kiểm chứng trên 18.4.1; để phase sau, cần máy test.
- **Trust-cache installer / arbitrary entitlement**: A14 dùng PPL. Trust cache runtime được PPL bảo vệ và cần entitlement `com.apple.private.pmap.load-trust-cache`; DarkSword chỉ có kernel R/W, không PPL bypass. Các repo kiểu `TrollStore-DarkSword` còn ghi entry 20 byte trong khi XNU 18 dùng entry 22 byte + sort, không persistence và không license. Không tích hợp; JIT hiện có của Lara vẫn dùng cho app đã có `get-task-allow`.

## Sự thật về “swap / RAM ảo” trên A14

Không có nút “thêm 4 GB RAM ảo” trong app này, vì nó sẽ là tính năng giả:

- iOS **không** có swap cho game đang chạy foreground như Android. Không thể biến SSD thành RAM cho một game foreground.
- iOS có **freezer / VM compressor** cho app bị treo nền; cơ chế này do kernel quản lý, không phải thứ một IPA có thể bật/tắt an toàn để tăng RAM cho game. Tài liệu XNU gọi freezer là một dạng swap giới hạn, nhưng nó không dùng cho game foreground.
- iOS 18 có **app swap** (`kern.memorystatus_swap_all_apps`), thường chỉ bật trên iPad M1 trở lên. Trên iPhone A14 giá trị này nhiều khả năng là `0`; tab Memory sẽ probe runtime và báo đúng như vậy. Nếu máy báo `1`, app mới cho phép gọi `MARK_PROCESS_COALITION_SWAPPABLE`.
- DeviceTree của đúng image iPhone 12 Pro Max / 18.4.1 cho thấy `kern.max_task_pmem = 3072` MB (trần mặc định) và `kern.entitled_max_task_pmem = 4096` MB (trần nếu app có entitlement tăng bộ nhớ); không có `kern.swap_all_apps`. Tab Memory cap slider ở 4096 MB; 4096 MB là trần danh nghĩa, không bảo đảm game sống sót dưới áp lực hệ thống.
- v0.3.1 không bơm cả active lẫn inactive lên 4 GB nữa. Khi app không còn active, iOS tự dùng lại inactive limit mặc định; đây là cách “auto reset khi về Home” ở tầng kernel thay vì một vòng lặp chạy nền.
- Thứ tab Memory làm được là cho game **ngưỡng jetsam cao hơn / ưu tiên cao hơn**, giúp giảm trường hợp bị kill vì vượt per-process limit. Nó **không tăng RAM vật lý**; dưới áp lực bộ nhớ toàn hệ thống iOS vẫn có thể kill game, và limit có thể bị RunningBoard ghi đè khi app đổi trạng thái.

## Không dùng TrollStore để “update”

- TrollStore chính thức mới nhất là **2.1.1** (01/04/2026). README upstream ghi rõ hỗ trợ `14.0 beta 2 – 16.6.1`, `16.7 RC (20H18)`, `17.0`; `17.0.1+` sẽ không được hỗ trợ trừ khi có lỗi CoreTrust thứ ba.
- Vì vậy **update TrollStore không giúp gì cho iOS 18.4.1**.
- Có fork như `Skibidiboi2000/TrollStore-DarkSword` tự nhận cài IPA unsigned bằng DarkSword, nhưng chưa có bằng chứng độc lập cho A14/18.4.1 và có issue báo kẹt ở bước exploit; không nằm trong repo này.

## Cài đặt

1. Tải `MemoryLab.ipa` từ artifact `memorylab-ipa` của workflow gần nhất, hoặc từ bản Release `v0.4.0`.
   Release có kèm `MemoryLab.ipa.sha256` để đối chiếu file tải về.
2. File IPA trong Release là **ad-hoc signed** (ldid), không có chứng chỉ Apple của bạn. Hãy ký lại bằng công cụ sideload bạn dùng (AltStore, SideStore, ESign, iLoader, Sideloadly…) với Apple ID / chứng chỉ của bạn.
3. Cài lên iPhone 12 Pro Max chạy iOS 18.4.1. **Đừng cập nhật iOS** trước khi dùng: DarkSword được vá trong 18.7.2 / 26.1 (theo Apple), và 18.4.1 không còn được ký để hạ cấp.
4. Không dùng TrollStore cho máy này — nó không chạy trên 18.4.1.

App dùng bundle ID `com.mobimi.memorylab` nên không ghi đè bản Lara gốc.

## Cách dùng

1. Mở tab đầu tiên → **Run Exploit** → chờ đến khi có dấu check.
2. Nếu thiếu offsets → **Fetch Kernelcache**.
3. Bấm **Initialize System** (hybrid: VFS + sandbox escape) → chờ cả hai bước xong. Bước này khuyến nghị và cần để map tên app; riêng Memory control chỉ cần K/R + offsets.
4. Sang tab **Memory** → chọn game đang chạy (mở game trước rồi quay lại app).
5. Bấm **Arm memory control** (session one-shot). App mở RemoteCall vào `launchd` để dùng `memorystatus_control`; không sửa uid, không ghi đĩa.
6. Chọn limit, chọn **Priority = Auto · 100 (recommended)** hoặc **High · 140** → bấm **Apply boost**.
7. App tự đặt **active** limit, tự đặt priority, verify rồi **đóng launchd session**. Nếu không đủ headroom, app từ chối và báo available/required.
8. **Reset to system default** đưa active/inactive về 3072 MB và priority về 100.
9. Nếu đổi trạng thái app làm limit bị ghi đè, Arm + Apply lại. Boost active mất khi tiến trình game thoát/respawn hoặc sau respring; khi game chỉ chuyển nền, active boost tự nhường chỗ cho inactive mặc định.

### Tab Memory có an toàn không?

- “Arm memory control” mở một RemoteCall (exception-port hijack) vào `launchd`. Đây là kỹ thuật mạnh và không chính thức; nó có thể không ổn định hoặc làm treo launchd. Nó là in-memory, không persistent.
- v0.3.1 tự đóng session sau Apply và khi MemoryLab rời foreground/tab; bạn vẫn có thể bấm **Close launchd session** thủ công.
- **Đừng force-quit MemoryLab từ app switcher khi session còn armed** — hãy bấm Close launchd session trước.
- Đừng dùng limit thấp hơn nhu cầu của game (fatal limit có thể kill ngay khi vượt). 140 là mức priority thủ công cao nhất còn được phép.
- Tab Performance chỉ đọc số liệu; nó không sửa thermal, không tắt daemon, không bật/tắt Low Power Mode.

## Build

Push lên `main` sẽ chạy `.github/workflows/build.yml` trên `macos-26`, dùng Xcode mới nhất, build Release cho `arm64e`, ký ad-hoc bằng `ldid`, kiểm tra IPA và upload artifact `memorylab-ipa`. Sau đó job `release` tạo/cập nhật Release `v0.4.0`.

Build local trên macOS:

```bash
brew install ldid
chmod +x scripts/build_ipa.sh
./scripts/build_ipa.sh
# → build/MemoryLab.ipa
```

Cấu trúc chính:

- `lara/kexploit/memctl.h`, `lara/kexploit/memctl.m` — launchd RemoteCall + lớp gọi `memorystatus_control`.
- `lara/views/memory/MemoryView.swift` — tab Memory.
- `.github/workflows/build.yml`, `scripts/build_ipa.sh` — build IPA + artifact/release.

## Rủi ro

- DarkSword là exploit thật, đã bị dùng trong các chiến dịch tấn công có chủ đích theo Google TAG; code khai thác công khai có thể gây **kernel panic, reboot, mất dữ liệu chưa lưu** hoặc làm máy không ổn định.
- Báo cáo 4 GB bị đơ/restart chưa có panic log để chốt nguyên nhân. v0.3.1 giảm rủi ro (active-only, headroom guard, priority ≤140, one-shot session) nhưng **không đảm bảo 4096 MB an toàn** — vẫn khuyến nghị 3072 MB.
- “Arm memory control” mở RemoteCall vào `launchd` — tiến trình quan trọng nhất của iOS. Nếu RemoteCall lỗi/timeout có thể làm treo hoặc reboot máy. Chỉ dùng trên máy của bạn, đã backup, không chứa dữ liệu quan trọng.
- Repo này không kèm chứng chỉ ký iOS; bạn tự ký IPA bằng tài khoản của mình.
- Job CI chỉ chứng minh **build + cấu trúc IPA**; chưa có kiểm thử thực tế trên iPhone 12 Pro Max 18.4.1. Hãy coi tab Memory là bản thử nghiệm.

## Credits & license

- Fork từ [rooootdev/lara](https://github.com/rooootdev/lara) (commit `879e3fa`), AGPL-3.0. Xem [NOTICE.md](NOTICE.md) và [LICENSE](LICENSE).
- DarkSword kernel exploit: [opa334/darksword-kexploit](https://github.com/opa334/darksword-kexploit), bản gốc [htimesnine/DarkSword-RCE](https://github.com/htimesnine/DarkSword-RCE).
- Nghiên cứu nguồn và mốc phiên bản: [docs/RESEARCH.md](docs/RESEARCH.md).
