## Trước khi sửa code
Đọc `docs/WORKFLOW.md`, định cỡ task và mở `.work/<id>/`. Đọc lại file đó sau khi context bị tóm tắt.
Việc `small`: làm thẳng, rồi `bash scripts/task.sh check <id> done`.
Loại khác: chỉ sửa code khi `bash scripts/task.sh check <id> build` exit 0; chỉ chạy lệnh có tác động ra ngoài khi `bash scripts/task.sh start <id>` exit 0; chỉ báo xong khi `bash scripts/task.sh check <id> done` exit 0.
Tính năng mới làm theo story: mỗi lúc một story đi trọn việc của người dùng, xong thì dừng cho họ bấm thử. Xem mục "Story" trong `docs/WORKFLOW.md` và `python3 scripts/story.py list`.
