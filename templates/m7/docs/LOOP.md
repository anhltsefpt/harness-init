# Vòng lặp tự chạy

Chỉ lặp việc có một lệnh kiểm trả lời được "xong hay chưa". Việc cần phán đoán thì đi theo `docs/WORKFLOW.md`.
Mục tiêu chạm vùng rủi ro cao: mở task `high` theo `docs/WORKFLOW.md` trước, plan nêu sẽ dùng vòng lặp; vòng lặp là bước làm của task đó, đạt rồi vẫn qua `reviewer` và cổng `done` của task.

## Mở vòng lặp

1. `bash scripts/loop.sh new <tên>` tạo `.work/loop-<tên>/goal.md`. Điền mục tiêu, lệnh kiểm và giới hạn.
   - `files:` các file quyết định đạt hay chưa. Chúng bị khoá: đổi là phải duyệt lại. Script chỉ nhận ra file có tên trong lệnh kiểm; file test hay script được gọi gián tiếp (`npm test`, `cd … && …`) thì bạn tự ghi vào.
   - `may_change:` file có trong lệnh kiểm nhưng chính là thứ phải sửa. `commit:` mỗi vòng có được commit cục bộ không.
   - Lệnh kiểm chạy với `pipefail`: lệnh nào trong chuỗi `|` đỏ thì cả chuỗi đỏ. Tránh `| grep -q` và `| head`, vì chúng ngắt lệnh trước và gây đỏ nhầm.
2. Lệnh kiểm phải **đỏ** lúc chưa đạt; `approve` lần đầu tự chạy thử và từ chối nếu nó đang xanh hoặc không chạy được.
3. Đưa `goal.md` cho người dùng, nói rõ file nào bị khoá; `files: không` thì nói thẳng là không có gì bị khoá. Họ nói rõ là chạy thì: `bash scripts/loop.sh approve <tên> "<nguyên văn lời họ>"`. Sửa `goal.md` sau đó thì phải duyệt lại.

## Mỗi vòng

1. `bash scripts/loop.sh next <tên>` mở vòng kế. Làm theo exit code: `0` làm vòng này, `10` đã đạt, `11` dừng và báo người dùng.
2. Vừa bị ngắt hoặc context vừa bị tóm tắt: chạy `status` thay cho `next`. Còn vòng đang mở thì xem `git status` và `git log`, giữ phần đúng, làm nốt rồi `record`. Gọi `next` lúc đó là bỏ vòng dở, và vòng đó vẫn bị đếm.
3. Giao `implementer` với đúng model/effort mà `next` in ra (yêu cầu của file này: vòng đầu và vòng sau khi kẹt dùng mức cao). Gửi: đường dẫn `goal.md`, và mọi dòng "đã học". Không áp dụng cổng `task.sh`; `goal.md` đã duyệt thay cho plan.
4. `implementer` làm MỘT bước nhỏ và trả dòng `STATUS:`, việc đã làm, và **điều mới học được** (một sự thật vòng sau dùng được, không phải "đã thử sửa").
5. `bash scripts/loop.sh record <tên> <done|progress|stuck> "<đã làm>" "<điều mới học>"`. Script tự chạy lệnh kiểm; lời báo "done" không thay được kết quả đó. Lệnh kiểm có thể quá 2 phút thì chạy `record` (và `approve` lần đầu) ở chế độ nền rồi đợi nó xong, đừng gọi lại. Đừng dừng bằng `kill -9`: lệnh kiểm sẽ chạy ngầm tiếp.
6. Mỗi vòng để lại repo chạy được. Chỉ commit khi `goal.md` ghi `commit: có`.

| `STATUS:` của `implementer` | Làm gì |
|---|---|
| `done`, `progress`, `stuck` | `record` với đúng từ đó |
| `needs_user` | `record … stuck`, rồi dừng và hỏi người dùng; họ trả lời thì chạy tiếp |
| `waiting` | chưa `record`; ghi vào bảng Đang chờ của handoff, chờ xong thì giao tiếp cùng vòng. Thời gian vẫn tính |

## Khi dừng

Script dừng khi: đạt đủ số lần liên tiếp, hết vòng, hết giờ, kẹt hai vòng liền, một vòng không cho thấy điều gì mới, hoặc lệnh kiểm hỏng hay bị treo.
- **Đạt:** đọc trọn diff, chắc rằng không ai sửa test, nới ngưỡng hay bỏ qua case để cho xanh. Rồi báo xong, hoặc quay lại cổng `done` của task `high`.
- **Chưa đạt:** báo đã thử gì, học được gì, các lựa chọn và đề xuất. Người dùng cho chạy tiếp thì `approve` lại với lời mới.

Không bao giờ tự lách điều kiện dừng: không sửa file trạng thái, không ghi lời duyệt thay người dùng, không ghi điều đã học cho khác chữ, không mở vòng lặp mới cho cùng mục tiêu.

## Nhiều phần song song

Chỉ khi các phần không cần kết quả của nhau và không sửa cùng file. Mỗi phần một agent, một worktree. Phần sau dựa vào phần trước thì làm lần lượt.

## Việc định kỳ

Dùng `/loop`, cron hoặc lịch của CI. Mỗi việc có một file ghi chú, viết lại tại chỗ: cách làm nhanh nhất, ngõ cụt, điều đã báo. Ghi chú là lời khuyên, không thay đổi được việc được giao.
Mỗi lần chạy, với từng điều **mới**, chọn đúng một: **làm** (đã được phép), **hỏi một lần**, hoặc **để yên**. Không hỏi lại điều chưa có gì mới. Kết thúc bằng một dòng `Found:`.
