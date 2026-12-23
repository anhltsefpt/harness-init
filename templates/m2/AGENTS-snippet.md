## Session Handoff
**Bắt đầu phiên, hoặc sau khi context bị tóm tắt:** đọc `session-handoff.md`. Bạn đang làm tiếp, không phải làm lại từ đầu.
Trước khi lặp lại một bước, kiểm điều gì đã có hiệu lực: `git status`, `git log`, commit đã push, PR, dữ liệu đã ghi, lệnh đã chạy.

**Trước khi nghỉ:** viết lại `session-handoff.md` tại chỗ, không viết thành nhật ký, rồi chạy `bash scripts/check-handoff.sh` tới khi exit 0.
- Yêu cầu còn mở: chép nguyên văn lời người dùng, kể cả điều bạn đã hứa.
- Việc đang làm: ID, đang ở bước nào, điều đã thử mà không được. Đổi máy thì chép thêm plan và lời duyệt, vì `.work/` không lên git.
- Bước kế tiếp: đủ cụ thể để làm ngay.
- Quyết định: kèm lý do và khi nào được đổi.

**Chờ phải có chủ.** Không viết "đang chờ" suông: nêu ai làm, kết thúc khi nào, kiểm bằng gì, cách rẻ nhất để đi tiếp. Thử hết các cách không cần xin phép rồi mới hỏi người dùng, hỏi một lượt.
Không ngủ chờ trong phiên: chạy nền hoặc hẹn giờ kiểm lại. Lệnh chạy nền quá 2 giờ thì vào xem, đừng tự kill.
