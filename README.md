# harness-init

Skill cho [Claude Code](https://claude.com/claude-code): dựng bộ **harness** cho một repo để agent làm việc dài hơi mà không lạc hướng. Harness gồm `AGENTS.md`, docs, `feature_list.json`, `init.sh`, luồng xử lý task, bàn giao phiên, script kiểm, subagent và vòng lặp tự chạy.

Skill đọc repo trước, đề xuất module phù hợp, hỏi bạn xác nhận trong một lượt, rồi mới tạo file.

> **English:** A Claude Code skill that sets up an agent harness for your repo: `AGENTS.md`, docs, feature list, task workflow, session handoff, check scripts, subagents and a goal loop. It reads the repo first and asks for confirmation before creating any file. The skill's content is in Vietnamese.

## Cài đặt

```bash
git clone https://github.com/anhltsefpt/harness-init.git ~/.claude/skills/harness-init
```

Hãy cài đúng đường dẫn trên, vì skill gọi script theo đường dẫn này. Cần có `bash`, `git` và `python3`. M8, M9 và M10 (chỉ cho mobile) cần thêm Xcode, Maestro và Node 22 trở lên.

## Cập nhật

Lấy bản mới của skill:

```bash
git -C ~/.claude/skills/harness-init pull
```

Rồi đưa bản mới vào từng repo đã dựng harness. Mở Claude Code trong repo đó và gõ:

```
/harness-init update
```

Skill so bản repo đang dùng (ghi trong `.harness-version`) với bản mới, cho bạn xem trước, rồi trộn phần mới vào và giữ chỗ bạn đã tùy biến. Chỗ nào xung đột thì để nguyên và báo lại. Việc trộn tự động áp dụng cho M2, M5, M7, M8, M9, M10; các module khác cần đọc diff và sửa tay.

Xem thay đổi của từng bản trong [CHANGELOG.md](CHANGELOG.md).

## Sử dụng

Mở Claude Code trong repo của bạn rồi gõ:

```
/harness-init
```

Hoặc nêu sẵn module: `/harness-init M1 M2 M5`.

## Các module

| Module | Nội dung | Khi nào cần |
|---|---|---|
| M1 · Nền tảng | Luật, docs, feature list, `init.sh` | Bất kỳ project nào agent làm hơn một task |
| M2 · Bàn giao phiên | Làm tiếp sau khi ngắt | Việc kéo qua nhiều phiên, nhiều máy hoặc nhiều agent |
| M3 · Phạm vi & tiếp nối | Từng feature một, progress, checklist | Nhiều feature phụ thuộc nhau, agent hay làm lan |
| M4 · Quan sát & hàng rào | Log có cấu trúc, script kiểm kiến trúc | Có lỗi sai dữ liệu im lặng, ranh giới kiến trúc dễ bị phá |
| M5 · Luồng task | Định cỡ, plan, tái hiện, review, cổng kiểm | Bất kỳ project nào agent sửa code |
| M6 · Chất lượng lâu dài | Benchmark, cleanup, quality doc | Dự án sống lâu, cần theo dõi hiệu năng hoặc chất lượng |
| M7 · Vòng lặp tự chạy | Mục tiêu, lệnh kiểm, tự biết dừng (cần M5) | Việc lặp lại hoặc định kỳ, không có người ngồi canh |
| M8 · **Chỉ cho mobile** | Chạy app thật trên simulator, ảnh hai máy, flow Maestro, so event, 5 tình huống mua (cần M5) | Chỉ app mobile Expo chạy trên iOS. Backend, web: bỏ qua |
| M9 · **Chỉ cho mobile** | Phát hành App Store: thử nâng cấp không mất dữ liệu, TestFlight, gửi duyệt, phát hành dần (cần M8) | Chỉ app mobile Expo iOS trên App Store. Backend, web: bỏ qua |
| M10 · **Chỉ cho app mobile mới** | Design: người dùng chọn mẫu và bản vẽ trước khi code, script giữ màu, chữ, icon đúng quy chuẩn, agent xem lần đầu (cần M8) | App Expo iOS mới bắt đầu làm giao diện. App cũ, backend, web: bỏ qua |

Mở `playbook.html` bằng trình duyệt để đọc chi tiết từng module.

## Kiểm thử

```bash
bash scripts/test-m5.sh
bash scripts/test-m2m7.sh
bash scripts/test-m8.sh
bash scripts/test-m9.sh
bash scripts/test-m10.sh
bash scripts/test-story.sh
bash scripts/test-update.sh
```

Các script chạy trong repo tạm, không đụng tới project của bạn.

## Nguồn và license

Dựa trên khóa học [learn-harness-engineering](https://github.com/walkinglabs/learn-harness-engineering) của WalkingLab (MIT).

Phát hành theo [MIT License](LICENSE).
