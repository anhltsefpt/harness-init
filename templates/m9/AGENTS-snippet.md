## Phát hành
Đọc `docs/RELEASE.md` trước khi đụng tới version, build number, TestFlight hay App Store Connect.
Chỉ phát hành bằng `node scripts/release.mjs`. Upload và gửi duyệt là hai task `operation` riêng, mỗi lần đều phải được người dùng duyệt.
Cấm OTA: không chạy `eas update`. Không tự bấm phát hành.
