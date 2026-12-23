---
name: harness-init
description: Dựng bộ harness (AGENTS.md, docs, feature_list.json, init.sh, luồng xử lý task theo cỡ việc, handoff, script kiểm, subagent, goal loop, chạy app mobile Expo trên simulator, phát hành iOS, design app mobile mới) cho một repo theo Harness Playbook M1–M10, hỏi người dùng xác nhận mọi thông tin riêng trước khi tạo file. Có chế độ update để đưa bản harness mới vào repo đã dựng. Use when user asks to "cập nhật harness", "update harness", "tạo harness", "khởi tạo harness", "dựng harness", "setup AGENTS.md", "harness init", or wants to prepare a repo for long-running agent work.
---

# Harness Init

Nguồn nội dung là `playbook.html` trong thư mục skill này; riêng file mẫu của M2, M5, M7, M8, M9, M10 nằm ở `templates/<module>/`. Đừng đọc cả playbook: dùng script để lấy đúng section cần.

```bash
S=~/.claude/skills/harness-init/scripts
$S/section.sh nguyen-tac chon-module   # luôn đọc đầu tiên
$S/section.sh m1 m2                    # chỉ các module đã chọn
$S/section.sh cau-hoi nghiem-thu       # khi hỏi / khi nghiệm thu
```

Mỗi section module có: Vấn đề, Khi nào cần, File tạo ra, Yêu cầu tối thiểu, **AI phải hỏi để xác nhận**, Template, Kiểm module hoạt động, Lỗi hay gặp.

**Chọn chế độ:** `/harness-init update` → mục "Cập nhật repo đã dựng harness". Còn lại → quy trình dưới đây.

## Quy trình (làm đúng thứ tự)

**1. Đọc repo, CHƯA tạo hay sửa file nào.** Đọc README, cấu trúc thư mục, package.json/Makefile/pyproject…, CI, docs, AGENTS.md/CLAUDE.md nếu đã có. Đọc `nguyen-tac` và `chon-module`.

**2. Tóm tắt những gì suy ra được.** Stack, lệnh cài/check/lint/test/build/chạy, các lớp kiến trúc, luồng chính. Mỗi ý kèm nguồn `file:dòng`. Ghi rõ ý nào là SUY ĐOÁN.

**3. Đề xuất module.** Repo có code thì M1 và M5 là mặc định; chỉ bỏ khi người dùng muốn hoặc repo đã có luồng riêng. Nếu người dùng đã nêu module thì dùng danh sách đó, nhưng vẫn báo nếu thấy thiếu hoặc thừa. Nếu chưa nêu, đề xuất từ M1–M10: mỗi module chọn có một lý do gắn với repo này, mỗi module bỏ có lý do bỏ. Chạy `section.sh` cho các module được chọn.
   **M8 và M9 chỉ dành cho app mobile Expo chạy trên iOS** (M9 thêm điều kiện: app lên App Store). Chỉ đề xuất khi `package.json` có `expo` và app có bản iOS. Repo backend, web, CLI, thư viện: không đề xuất, không hỏi, không chép file nào của M8, M9; người dùng tự chọn thì nói rõ là nó không có tác dụng ở đó. Monorepo: chỉ dựng M8, M9, M10 trong thư mục app mobile.
   **M10 chỉ dành cho app mobile MỚI** (Expo iOS, chưa phát hành, giao diện chưa làm hoặc mới có vài màn). App đã có nhiều màn: không đề xuất, vì luật sẽ báo lỗi hàng loạt trên màn cũ.

**4. Hỏi xác nhận, gom vào MỘT lượt rồi DỪNG.**
- Chỉ hỏi các câu trong mục "AI phải hỏi để xác nhận" của module đã chọn mà repo không tự trả lời được.
- Đánh số câu hỏi. Câu nào cũng kèm đề xuất mặc định, để người dùng chỉ cần trả lời "OK" hoặc sửa.
- Chưa rõ thì bắt buộc phải hỏi: tiêu chí pass của từng feature, ngoài phạm vi, vùng cấm đụng, bằng chứng "app chạy được", ngưỡng số liệu.
- Hỏi luôn việc chọn module ở bước 3 trong cùng lượt này.

**5. Tạo file, chỉ sau khi người dùng xác nhận.**
- M2, M5, M7, M8, M9, M10: chép nguyên file từ `templates/<module>/` (`docs/`, `scripts/`, `e2e/` vào thư mục cùng tên; `agents/` vào `.claude/agents/`; `AGENTS-snippet.md` thành một mục trong `AGENTS.md`; file còn lại vào gốc project), chỉ thay các chỗ `{{…}}` và ngày. M5, M7 thêm `.work/` vào `.gitignore`. M7 và M8 cần M5; M9 và M10 cần M8. M10: làm bước "Chọn hướng" trong `docs/DESIGN.md` với người dùng trước, rồi mới điền file. `settings-snippet.json` của M9: gộp vào `.claude/settings.json`, không chép. File cùng tên đã có thì hỏi trước.
- Module khác: lấy template trong section module rồi điền bằng thông tin đã xác nhận hoặc đọc được từ repo. Không tự bịa.
- Bỏ luật chung chung. Dòng nào cũng phải trả lời được: "thiếu dòng này thì agent sẽ làm sai gì?"
- `feature_list.json`: chia theo story, tức việc người dùng làm trọn được, không theo màn hình hay tầng code. Mọi status là `not-started`, `evidence` và `testedAt` để trống. Người dùng xác nhận danh sách xong thì chạy `python3 scripts/story.py approve "<lời họ>"`.
- Repo đã có harness: chỉ bổ sung phần thiếu, không ghi đè. Thay đổi lớn thì hỏi trước.
- `CLAUDE.md` chỉ gồm `@AGENTS.md` cộng lệnh nhanh, không chép lại nội dung.
- Cuối cùng chạy `~/.claude/skills/harness-init/scripts/update.py stamp` ở gốc project để ghi `.harness-version`. File này phải được commit, vì lần update sau so từ mốc đó.

**6. Tự kiểm.**
- `bash init.sh` → ghi exit code.
- Với MỖI script kiểm (init.sh, check-architecture.sh, benchmark.sh, cleanup-scanner.sh…): cố tình gây một lỗi, xác nhận script exit khác 0, rồi hoàn tác. Script chưa từng thấy báo FAIL thì coi như chưa kiểm.
- Có M5: chạy `~/.claude/skills/harness-init/scripts/test-m5.sh` và `test-story.sh`; có M2 hoặc M7: chạy `test-m2m7.sh`; có M8: `test-m8.sh`; có M9: `test-m9.sh`; có M10: `test-m10.sh`, cùng thư mục (thử script mẫu trong repo tạm, chạy song song được).
- Làm theo mục "Kiểm module hoạt động" của từng module đã chọn.
- `~/.claude/skills/harness-init/scripts/check-harness.sh` (chạy ở gốc project; harness đang dùng thì thêm `--in-use`) → kiểm placeholder, JSON, status, `@AGENTS.md`, `set -euo pipefail`, đủ file M2/M5/M7/M8/M9/M10, quyền và model/effort của agent.

**7. Báo cáo.** Dùng bảng `| điều kiện | bằng chứng (lệnh + kết quả) | ✅/❌ |`, có ít nhất các dòng của section `nghiem-thu`. Mục nào ❌ hoặc chưa kiểm thì ghi đúng trạng thái đó. Sau bảng, liệt kê file đã tạo và các câu hỏi còn để ngỏ.

## Cập nhật repo đã dựng harness
Chạy ở gốc project, `U=~/.claude/skills/harness-init/scripts/update.py`.
1. `$U check` → chỉ xem. Báo thiếu `.harness-version` thì đọc `git log` của skill, so file trong repo để tìm commit gần nhất, hỏi người dùng rồi `$U stamp <commit>`.
2. Đọc `CHANGELOG.md` của skill (module repo chưa dùng thì bỏ qua; riêng M10 không đề xuất cho app cũ), tóm tắt cho người dùng: có gì mới, file nào trộn được, file nào phải trộn tay. **Dừng, chờ đồng ý.**
3. `$U apply`. Chỗ đã tùy biến được giữ nguyên. File cần sửa mà chưa commit thì lệnh dừng, không ghi gì.
4. Mục `✋`: tự đưa phần mới vào, giữ ý của phần tùy biến; hai bên trái nhau thì hỏi. Xong hết mới chạy `$U stamp`.
5. `playbook.html` có đổi: script không trộn M1, M3, M4, M6. Đọc diff, đề xuất sửa phần liên quan tới module repo đang dùng.
6. Tự kiểm: `check-harness.sh --in-use`, rồi báo cáo diff. Chỉ commit khi người dùng yêu cầu.

## Lỗi hay gặp
- Tạo file trước khi hỏi, hoặc tự điền lệnh và ngưỡng mà không ghi nguồn.
- Viết evidence mẫu, hoặc để sẵn `pass` trong feature_list.
- Script kiểm có regex quá hẹp hoặc đếm lỗi trong subshell, nên luôn báo PASS (xem "Lỗi hay gặp" của M4 và M6).
- Tự viết lại file M2/M5/M7/M8/M9/M10 thay vì chép mẫu, nên mất luật hoặc script chưa được kiểm.
- Thêm module "cho đủ bộ" khi project chưa gặp vấn đề mà module đó giải quyết.

## Sửa chính bộ harness
Chỉ đưa vào thứ dùng được cho nhiều repo và gắn với một lỗi đã gặp thật; thứ riêng của một project thì để trong `AGENTS.md` của project đó.
Sửa đúng nguồn: M2, M5, M7, M8, M9, M10 ở `templates/`; nội dung module ở `playbook.html`; quy trình ở file này. Lỗi của script thì thêm ca test trước khi sửa. Ghi một dòng vào `CHANGELOG.md`, rồi commit: project chỉ nhận được thay đổi đã commit. Không viết lại lịch sử git, vì `.harness-version` trỏ tới commit.
Muốn đổi tên hoặc thêm section thì giữ nguyên dạng `<section id="...">…</section>`, vì `section.sh` dựa vào dấu này.
Sửa `templates/` thì chạy lại `scripts/test-m5.sh`, `scripts/test-story.sh` và `scripts/test-m2m7.sh`. Sửa `templates/m5` hoặc `templates/m8` thì chạy thêm `scripts/test-m8.sh`, `scripts/test-m9.sh` và `scripts/test-m10.sh`; sửa `templates/m9` hoặc `templates/m10` thì chạy script test cùng tên. Sửa `update.py` thì chạy `scripts/test-update.sh`.
