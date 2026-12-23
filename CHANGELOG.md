# Changelog

Mỗi mục nêu: đổi gì, vì sao, và repo đã dựng harness cần làm gì. Bản mới nhất ở trên.

## 2026-12-23

- Thêm M9, **chỉ cho app mobile** lên App Store: kiểm bản Release, thử cài đè lên bản đang trên store, upload và gửi duyệt có người dùng duyệt từng bước, cấm OTA. Vì sao: bản cập nhật từng làm mất ảnh của người dùng, mà iOS không quay về bản cũ được.
- Thêm M8, **chỉ cho app mobile** (Expo, iOS), repo backend hay web không bị ảnh hưởng: agent phải chạy app thật và nộp bằng chứng thì mới qua cổng `done`. Vì sao: trước đây cổng chỉ kiểm có chữ, nên agent báo xong khi app chưa chạy.
- M5: `task.sh check <id> done` chạy mọi script trong `scripts/gates/`; task `small` ghi thêm dòng `base:`. Repo đang có M5: chạy `/harness-init update`.
- Thêm `scripts/update.py` và `/harness-init update`: đưa bản mới vào repo đã dựng harness, giữ chỗ đã tùy biến.
- Thêm `.harness-version` trong mỗi repo, ghi commit của harness đang dùng.
- Repo dựng trước bản này: chạy `update.py stamp <commit lúc dựng>` một lần.

## Bản đầu

- Module M1–M7, script kiểm và file mẫu.
