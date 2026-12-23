# Phát hành app mobile (Expo, iOS)

Chỉ áp dụng cho app mobile. Cần `docs/WORKFLOW.md` và `docs/MOBILE.md`.

## Luật
- **Cấm OTA.** Không chạy `eas update`. Mọi thay đổi đi qua App Store.
- Bản được kiểm và bản được upload phải là cùng một commit. Script build từ bản sao sạch ở `~/.harness-releases/`, nên thay đổi chưa commit không vào bản phát hành.
- Không tự bấm phát hành, không tự tạm dừng. Thấy bất thường thì báo người dùng.
- Không in khoá, không commit file `.p8`.

## Các bước

| Bước | Ai | Lệnh |
|---|---|---|
| 1. Tăng `version` và `ios.buildNumber`, viết "có gì mới" vào `store-assets/release-notes.json`, commit | agent | |
| 2. Kiểm mọi cổng | agent | `node scripts/release.mjs check` |
| 3. Mở task upload, chạy thử, cho `reviewer` đọc | agent | `task.sh new <id> operation`, `release.mjs upload <id> --dry-run` |
| 4. Duyệt lần một | **người dùng** | `task.sh approve <id> "<lời duyệt>"` |
| 5. Upload lên TestFlight | agent | `task.sh start <id>`, rồi `release.mjs upload <id>` |
| 6. Mua thử trên iPhone thật | **người dùng** | xem checklist dưới; agent ghi `release.mjs purchase-ok "<lời họ>"` |
| 7. Mở task gửi duyệt, chạy thử, cho `reviewer` đọc | agent | `release.mjs submit <id2> --dry-run` |
| 8. Duyệt lần hai | **người dùng** | `task.sh approve <id2> "<lời duyệt>"` |
| 9. Gửi Apple | agent | `task.sh start <id2>`, rồi `release.mjs submit <id2>` |
| 10. Apple duyệt xong thì bấm phát hành | **người dùng** | App Store Connect |
| 11. Theo dõi 24 giờ, ngày 1, ngày 3 | agent | `release.mjs status` |

Trong `ops.md`: `command:` là đúng một lệnh `node scripts/release.mjs <lệnh> <id>`; `files:` gồm `scripts/release.mjs`, `scripts/mobile.mjs`, `release.config.json`, `mobile.config.json` và script upload; `rollback:` ghi rõ App Store không quay về bản cũ được, chỉ tạm dừng phát hành dần rồi ra bản vá.

## `check` kiểm gì
- Đúng app, đúng tài khoản: bundle ID trên App Store Connect khớp với repo.
- Version lớn hơn bản trên store, build number chưa dùng.
- Biến môi trường production khớp `envRules`: không trống, không phải khoá thử.
- Có báo crash cho lỗi JS và lỗi native, và công cụ không bị tắt từ xa (`crash.remote`).
- Không có chỗ nào gọi `eas update`.
- Smoke trên bản Release; thêm iPad khi app bật `supportsTablet`.
- **Nâng cấp:** cài bản đang trên store, tạo dữ liệu, cài đè bản mới, tìm lại dữ liệu. Đếm số dòng từng bảng và số file; giảm là chặn.

Bản Release chạy thử dùng `simEnv` để không gửi event vào số liệu thật và không gọi dịch vụ tốn tiền. Vì vậy cấu hình production chỉ được kiểm bằng `envRules`; lần chạy thật đầu tiên của nó là trên TestFlight.

`baselineEnv` (không bắt buộc) thêm biến chỉ cho bản cũ, khi bản cũ không vào được app trên simulator, ví dụ bị chặn ở paywall vì simulator không tải được gói. Phần lưu dữ liệu phải vẫn là code thật.

**Không kiểm:** người dùng nhảy cóc nhiều bản. Bản mới đổi cấu trúc dữ liệu thì nêu rủi ro này khi xin duyệt.

## Thử nâng cấp
- Lần đầu dùng: `release.mjs live` để biết bản trên store, tìm commit có đúng version và build đó, hỏi người dùng nếu không chắc, rồi `release.mjs baseline <commit>`. Các bản upload bằng script này về sau được ghi lại tự động.
- `seed.yaml` chạy trên bản **cũ**, `verify-upgrade.yaml` chạy trên bản **mới**. Thêm loại dữ liệu mới thì sửa cả hai flow và mục `data`.
- Bản mới cố ý xoá dữ liệu: hỏi người dùng, họ đồng ý thì ghi `"allowedLoss": { "bảng x": "<nguyên văn lời họ>" }`.

## Checklist mua thử trên máy thật
Đưa nguyên danh sách này cho người dùng:
1. Mở bản TestFlight mới. Paywall hiện đủ gói, giá và thời gian dùng thử đúng.
2. Mua một gói. Phần premium mở khoá ngay.
3. Tắt hẳn app, mở lại: vẫn còn premium.
4. Xoá app, cài lại, bấm Restore: premium trở lại.
5. Mở một tính năng dùng dịch vụ thật (AI, server): chạy được.

## Sau khi phát hành
- **24 giờ:** dashboard analytics đã có event của version mới.
- **Ngày 1 và ngày 3:** crash của version mới, review mới, phễu mua hàng so với bản trước.
- Bất thường: báo người dùng kèm số liệu và đề xuất. Họ đồng ý tạm dừng thì mở task `operation` với `release.mjs pause <id>`. Người chủ động bấm cập nhật vẫn nhận bản mới, và người đã cập nhật chỉ hết lỗi khi có bản vá.
