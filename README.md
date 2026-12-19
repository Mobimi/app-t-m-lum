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
- Tab **Memory** mới:
  - liệt kê app user đang chạy (uid 501);
  - đặt jetsam memory limit (fatal, active + inactive) cho app được chọn, hoặc trả về mặc định;
  - đổi jetsam priority (100 / 140 / 150 / 160);
  - đọc limit hiện tại của app;
  - dò `kern.memorystatus_swap_all_apps`; chỉ hiện nút “mark swappable” khi kernel thực sự bật app swap.
- `memctl.c`: lớp C gọi `memorystatus_control` sau khi tạm thời cấp uid 0 **trong kernel memory** cho tiến trình app.

## Sự thật về “swap / RAM ảo” trên A14

Không có nút “thêm 4 GB RAM ảo” trong app này, vì nó sẽ là tính năng giả:

- iOS **không** có swap cho game đang chạy foreground như Android. Không thể biến SSD thành RAM cho một game foreground.
- iOS có **freezer**: từ lâu đã tự nén và ghi bộ nhớ của app đang bị treo nền ra swap file; cơ chế này do kernel quản lý, không phải thứ một IPA có thể bật/tắt an toàn để tăng RAM cho game.
- iOS 18 có **app swap** (`kern.memorystatus_swap_all_apps`), thường chỉ bật trên iPad M1 trở lên. Trên iPhone A14 giá trị này nhiều khả năng là `0`; tab Memory sẽ probe runtime và báo đúng như vậy. Nếu máy báo `1`, app mới cho phép gọi `MARK_PROCESS_COALITION_SWAPPABLE`.
- Thứ tab Memory làm được là cho game **ngưỡng jetsam cao hơn / ưu tiên cao hơn**, giúp giảm trường hợp bị kill vì vượt per-process limit. Nó **không tăng RAM vật lý**; dưới áp lực bộ nhớ toàn hệ thống iOS vẫn có thể kill game, và limit có thể bị RunningBoard ghi đè khi app đổi trạng thái.

## Không dùng TrollStore để “update”

- TrollStore chính thức mới nhất là **2.1.1** (01/04/2026). README upstream ghi rõ hỗ trợ `14.0 beta 2 – 16.6.1`, `16.7 RC (20H18)`, `17.0`; `17.0.1+` sẽ không được hỗ trợ trừ khi có lỗi CoreTrust thứ ba.
- Vì vậy **update TrollStore không giúp gì cho iOS 18.4.1**.
- Có fork như `Skibidiboi2000/TrollStore-DarkSword` tự nhận cài IPA unsigned bằng DarkSword, nhưng chưa có bằng chứng độc lập cho A14/18.4.1 và có issue báo kẹt ở bước exploit; không nằm trong repo này.

## Cài đặt

1. Tải `MemoryLab.ipa` từ artifact `memorylab-ipa` của workflow gần nhất, hoặc từ bản Release `v0.3.0`.
2. File IPA trong Release là **ad-hoc signed** (ldid), không có chứng chỉ Apple của bạn. Hãy ký lại bằng công cụ sideload bạn dùng (AltStore, SideStore, ESign, iLoader, Sideloadly…) với Apple ID / chứng chỉ của bạn.
3. Cài lên iPhone 12 Pro Max chạy iOS 18.4.1. **Đừng cập nhật iOS** trước khi dùng: DarkSword được vá trong 18.7.2 / 26.1 (theo Apple), và 18.4.1 không còn được ký để hạ cấp.
4. Không dùng TrollStore cho máy này — nó không chạy trên 18.4.1.

App dùng bundle ID `com.mobimi.memorylab` nên không ghi đè bản Lara gốc.

## Cách dùng

1. Mở tab đầu tiên → **Run Exploit** → chờ đến khi có dấu check.
2. Nếu thiếu offsets → **Fetch Kernelcache**.
3. Bấm **Initialize System** (hybrid: VFS + sandbox escape) → chờ cả hai bước xong.
4. Sang tab **Memory**.
5. Bấm **Arm memory control**. App tạm thời sửa uid/gid của chính nó thành 0 trong kernel memory; nếu sandbox vẫn chặn `memorystatus_control`, nó thử dùng MAC label của launchd. Không ghi gì xuống đĩa. Đóng app là thay đổi biến mất.
6. Chọn game đang chạy (mở game trước rồi quay lại app).
7. Kéo **limit** → **Apply memory limit**; hoặc **Reset to system default**.
8. Chọn **Jetsam priority** → **Apply priority**. Khuyến nghị 140–150; 160 là band Home, rủi ro hơn.
9. Nếu đổi trạng thái app làm limit bị ghi đè, chọn lại app và apply lại. Limit mất khi tiến trình game thoát/được respawn hoặc sau respring.

### Tab Memory có an toàn không?

- “Arm memory control” làm app hiện tại trở thành uid 0 **trong bộ nhớ** (và có thể mang MAC label của launchd nếu fallback). Đây là quyền rất mạnh, nhưng chỉ tồn tại trong tiến trình này cho đến khi app thoát/respring.
- Nếu không muốn giữ quyền đó, bấm **Restore credentials**.
- Đừng dùng limit thấp hơn nhu cầu của game (fatal limit có thể kill ngay khi vượt). Đừng đặt 160 cho app khác nếu không hiểu rõ hậu quả.

## Build

Push lên `main` sẽ chạy `.github/workflows/build.yml` trên `macos-26`, dùng Xcode mới nhất, build Release cho `arm64e`, ký ad-hoc bằng `ldid`, kiểm tra IPA và upload artifact `memorylab-ipa`. Sau đó job `release` tạo/cập nhật Release `v0.3.0`.

Build local trên macOS:

```bash
brew install ldid
chmod +x scripts/build_ipa.sh
./scripts/build_ipa.sh
# → build/MemoryLab.ipa
```

Cấu trúc chính:

- `lara/kexploit/memctl.h`, `lara/kexploit/memctl.c` — lớp gọi `memorystatus_control` + arm/restore.
- `lara/views/memory/MemoryView.swift` — tab Memory.
- `.github/workflows/build.yml`, `scripts/build_ipa.sh` — build IPA + artifact/release.

## Rủi ro

- DarkSword là exploit thật, đã bị dùng trong các chiến dịch tấn công có chủ đích theo Google TAG; code khai thác công khai có thể gây **kernel panic, reboot, mất dữ liệu chưa lưu** hoặc làm máy không ổn định.
- “Arm memory control” tạm thời cấp uid 0 / bỏ ràng buộc sandbox cho app. Chỉ dùng trên máy của bạn, đã backup, không chứa dữ liệu quan trọng.
- Repo này không kèm chứng chỉ ký iOS; bạn tự ký IPA bằng tài khoản của mình.
- Job CI chỉ chứng minh **build + cấu trúc IPA**; chưa có kiểm thử thực tế trên iPhone 12 Pro Max 18.4.1. Hãy coi tab Memory là bản thử nghiệm.

## Credits & license

- Fork từ [rooootdev/lara](https://github.com/rooootdev/lara) (commit `879e3fa`), AGPL-3.0. Xem [NOTICE.md](NOTICE.md) và [LICENSE](LICENSE).
- DarkSword kernel exploit: [opa334/darksword-kexploit](https://github.com/opa334/darksword-kexploit), bản gốc [htimesnine/DarkSword-RCE](https://github.com/htimesnine/DarkSword-RCE).
- Nghiên cứu nguồn và mốc phiên bản: [docs/RESEARCH.md](docs/RESEARCH.md).
