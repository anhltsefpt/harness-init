# Changelog

Mỗi mục nêu: đổi gì, vì sao, và repo đã dựng harness cần làm gì. Bản mới nhất ở trên.

## 2026-12-24

- M10: storyboard. Task `feature` không qua cổng `build` khi người dùng chưa duyệt storyboard cả luồng (`design.mjs board`), và script soát khung cụt đường hoặc thiếu. Vì sao: chỉ duyệt từng màn thì agent tự thêm màn mở đầu, màn kết và lối vào mà người dùng không biết. Repo đang có M10: chạy `/harness-init update`; task đang làm dở phải có storyboard thì mới báo xong được.
- M5: `task.sh check <id> build` của task `feature` chạy mọi script trong `scripts/gates/build/`. Không có thư mục này thì như cũ.

## 2026-12-23

- M5: làm theo story. `feature_list.json` chia theo việc người dùng làm trọn được; `scripts/story.py` giữ mỗi lúc một story, chạy lại mọi story cũ, và chờ người dùng bấm thử rồi mới cho làm tiếp. Vì sao: làm theo màn hình thì màn nào cũng qua cổng mà nút bấm không dẫn tới đâu. Repo đang có M5: chạy `/harness-init update`; chưa khai story thì mọi thứ như cũ.
- M10: `design.mjs lint` chặn nút không có `onPress`.
- Thêm M10, **chỉ cho app mobile mới**: người dùng chọn app mẫu và bản vẽ trước khi code; script chặn màu, cỡ chữ, bo góc, icon ngoài quy chuẩn; agent chỉ xem ảnh để thử màn có dễ hiểu không. Vì sao: người dùng thấy giao diện agent làm xấu và không đúng ý. App đã có harness: không cần làm gì.
- M8: `mobile.mjs` tách hàm `changedApp` để M10 dùng; app chưa bán gì (`money: []`) thì `doctor` không đòi flow mua. `docs/MOBILE.md` thêm ba chỗ hay kẹt.
- Thêm M9, **chỉ cho app mobile** lên App Store: kiểm bản Release, thử cài đè lên bản đang trên store, upload và gửi duyệt có người dùng duyệt từng bước, cấm OTA. Vì sao: bản cập nhật từng làm mất ảnh của người dùng, mà iOS không quay về bản cũ được.
- Thêm M8, **chỉ cho app mobile** (Expo, iOS), repo backend hay web không bị ảnh hưởng: agent phải chạy app thật và nộp bằng chứng thì mới qua cổng `done`. Vì sao: trước đây cổng chỉ kiểm có chữ, nên agent báo xong khi app chưa chạy.
- M5: `task.sh check <id> done` chạy mọi script trong `scripts/gates/`; task `small` ghi thêm dòng `base:`. Repo đang có M5: chạy `/harness-init update`.
- Thêm `scripts/update.py` và `/harness-init update`: đưa bản mới vào repo đã dựng harness, giữ chỗ đã tùy biến.
- Thêm `.harness-version` trong mỗi repo, ghi commit của harness đang dùng.
- Repo dựng trước bản này: chạy `update.py stamp <commit lúc dựng>` một lần.

## Bản đầu

- Module M1–M7, script kiểm và file mẫu.
