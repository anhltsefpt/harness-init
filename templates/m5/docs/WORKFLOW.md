# Luồng xử lý một task

Đọc file này trước khi sửa code, và đọc lại sau khi context bị tóm tắt.
Câu hỏi chỉ tra cứu thì trả lời luôn, không vào luồng này.

## 1. Định cỡ

Xét từ trên xuống, dừng ở dòng đầu tiên khớp. Không chắc thì chọn dòng nặng hơn.

| Loại | Điều kiện | Các bước |
|---|---|---|
| `operation` | Không đổi code mà tác động ra ngoài và khó hoàn tác: xoá hay sửa dữ liệu thật, chạy migration production, deploy, đổi giá hay cấu hình trên dịch vụ ngoài | ops → `reviewer` → người dùng duyệt → chạy |
| `small` | Đủ cả 3: một chỗ nêu tên được; không đổi luật, giá trị nghiệp vụ hay ý nghĩa; nhìn là kiểm được. Không phải hành vi sai (đó là `bug`, trừ lỗi câu chữ), không thuộc rủi ro cao | làm thẳng |
| `bug` | Có hành vi sai cần sửa | brief → `reproducer` → sửa |
| `refactor` | Đổi cấu trúc code, mọi hành vi giữ nguyên. Đổi schema, API hay giá không phải refactor | brief → bổ sung check bảo vệ → sửa |
| `feature` | Còn lại | brief → plan → người dùng duyệt → `implementer` |

Đổi câu chữ mà nghĩa giữ nguyên, lỗi chính tả: `small`. Một câu chữ nằm ở nhiều file ngôn ngữ vẫn tính là một chỗ.

**Rủi ro cao** (`high`) khi task **sửa chính** phần sau, không phải chỉ xảy ra gần nó: {{VÙNG_RỦI_RO: ví dụ dữ liệu người dùng, migration, đăng nhập, thanh toán, xoá, số liệu để ra quyết định}}; hoặc khi người dùng yêu cầu làm kỹ. Rủi ro cao phải qua `reviewer`.

Project có quy trình deploy riêng thì theo quy trình đó, không mở `operation`.

## Story

App hoặc tính năng mới có nhiều phần thì chia theo **việc người dùng làm trọn được**, không chia theo màn hình, tầng code hay file. Chia theo màn thì màn nào cũng đẹp mà nút bấm không dẫn tới đâu.

**Viết danh sách** trong `feature_list.json`, xếp theo thứ tự làm. Mỗi story có:
- `story`: "Tôi muốn … để …", lời của người dùng app.
- `description`: thấy gì thì coi là xong, tính từ lúc mở app.
- `check`: một lệnh đi hết việc đó như người dùng thật, bắt đầu từ lúc mở app. `{task}` được thay bằng id task. Ví dụ mobile: `node scripts/mobile.mjs run {task} e2e/story-cook.yaml`.

Story quá lớn khi làm hơn một ngày hoặc `description` có hơn ba điều: tách thành hai việc nhỏ mà mỗi việc vẫn trọn. Story đầu tiên là đường ngắn nhất cho thấy app có ích.

Đưa người dùng duyệt cả danh sách: `python3 scripts/story.py approve "<lời họ>"`.

**Làm từng story**, task `feature` cùng id với story:
1. Làm đủ giao diện, dữ liệu, lưu trữ cho story đó. Phần chưa tới lượt thì **không hiện ra**: không để nút bấm không ra gì.
2. `python3 scripts/story.py verify <id>` chạy story này và mọi story trước. Story cũ đỏ là việc mới làm hỏng nó.
3. Qua cổng `done`, rồi **dừng**. Nói người dùng mở app ở đâu và bấm những bước nào để tự thử.
4. Họ đồng ý: `python3 scripts/story.py accept <id> "<lời họ>"`, rồi mới sang story sau. Họ chê thì sửa trong chính story đó.

Người dùng cho làm liền nhiều story (ví dụ chạy qua đêm): `python3 scripts/story.py batch <số> "<lời họ>"`. Chỉ tính cho lần đó.
Việc không thuộc story nào: ghi `story: không, <lý do>` trong `task.md`.

## 2. Mở task

`bash scripts/task.sh new <id> <loại> [high]` tạo `.work/<id>/`. Có feature list thì dùng feature ID; bug của feature đó dùng `<feature-id>-<tên ngắn>`.

**`small`:** chỉ một file. Chép lời người dùng, ghi `skip_plan_because`, sửa, ghi `verified`, chạy `check <id> done`. Bỏ qua mục 3 và 5.

**Loại khác**, điền `task.md`:
- **Lời người dùng:** chép nguyên văn. Lời này thắng mọi diễn giải, kể cả của bạn.
- **Xong khi:** câu đúng/sai được. Báo cáo cuối sẽ được chấm theo đây.
- **Pre-flight:** thử trước khả năng kiểm và giao bằng lệnh không đổi gì (test chạy được, simulator mở được, `git push --dry-run` nếu cần push). Thiếu gì thì báo ngay, kèm phần làm được trong lúc chờ.

Yêu cầu dựa trên điều không đúng thì nói thẳng và hỏi trước khi làm phần phát sinh.

## 3. Trước khi làm

**Plan (`feature`).** Việc vài dòng thì phiên chính tự viết plan vài dòng. Lớn hơn thì gọi `planner`; nó chỉ đọc và trả nội dung, phiên chính ghi vào `plan.md` rồi đưa người dùng.
- Dữ kiện thì tự tìm. Chỉ hỏi điều người dùng phải đánh đổi: đánh số, kèm đề xuất, được gì và mất gì.
- Câu phụ thuộc câu khác thì để vòng sau. Mỗi vòng viết lại trọn `plan.md`.
- Muốn lật một quyết định cũ thì hỏi riêng, nêu quyết định đó nằm ở đâu.
- Tách nhiều phần chỉ khi mỗi phần tự có ích và có cách kiểm riêng. Không cắt theo file hay tầng.

**Duyệt.** Chỉ khi người dùng nói rõ là làm: `bash scripts/task.sh approve <id> "<nguyên văn lời họ>"`.
Khen, chọn một phương án hay trả lời câu hỏi chưa phải lệnh làm. File đổi sau khi duyệt thì phải duyệt lại. Duyệt plan không phải duyệt push, merge hay deploy.
Vòng lặp chạy không người: lời duyệt là câu trong `goal.md` đã được người dùng duyệt và nêu đúng phạm vi này. Không áp dụng cho `operation`.

**Tái hiện (`bug`).** `reproduced: yes` thì sửa luôn. `no` thì dừng và hỏi; người dùng vẫn muốn sửa thì `approve`, rồi phiên chính tự sửa.

**Refactor.** Ghi vào `guard_checks:` các check sẽ đỏ khi hành vi đổi. Kiểm type và lint không tính. Sửa hết nơi gọi, bỏ luôn đường cũ.

**Operation.** Điền `ops.md`: đúng lệnh, các file nó dùng, phạm vi, kết quả chạy thử, cách khôi phục. Cho `reviewer` đọc theo mục 5, đưa người dùng cả `ops.md` lẫn kết quả review, họ đồng ý thì `approve`.
Ngay trước khi chạy: `bash scripts/task.sh start <id>`, exit 0 thì chạy đúng lệnh đã duyệt, một lần. Bị ngắt giữa chừng thì kiểm điều gì đã có hiệu lực, không chạy lại.

**Cổng:** `bash scripts/task.sh check <id> build` phải exit 0 rồi mới sửa code (`operation` dùng `start` thay cho lệnh này).

## 4. Làm

- `feature` có plan, `bug` đã tái hiện: giao `implementer`. Còn lại, và việc chỉ vài dòng: phiên chính làm.
- Giao việc bằng đường dẫn `.work/<id>/`, không kể lại bằng lời.
- `implementer` kết thúc bằng dòng `STATUS:`. Chọn bước kế theo dòng đó: `done` → mục 5; `needs_user` → gom hỏi; `waiting` → xem "Chờ và bị kẹt"; `stuck` → dòng dưới. Thiếu dòng này thì hỏi lại nó, đừng đoán.
- `implementer` bị kẹt: báo người dùng và hỏi trước khi chạy lại bằng model/effort cao hơn.

**Check đỏ:** ghi một dòng vào `checks.md` trước khi sửa hay chạy lại.

| Loại | Nghĩa | Cần bằng chứng |
|---|---|---|
| `own-regression` | Do thay đổi của mình | log chỉ ra chỗ sai |
| `baseline-blocked` | Đỏ sẵn, không do mình | chính check đó đỏ trên code gốc |
| `suspected-flake` | Lúc đỏ lúc xanh | không áp dụng cho test mình vừa thêm hoặc sửa |
| `unknown` | Chưa rõ | điều tra một lần, còn chưa rõ thì báo |

Tiếp tục sửa khi mỗi lần thử còn cho thấy điều mới. Một lần không cho thấy gì mới thì dừng và báo.
Không sửa test, nới ngưỡng hay thêm retry để cho qua.
Test mới hoặc vừa sửa: phá code để thấy nó đỏ, rồi khôi phục.

**Chờ và bị kẹt:** nêu ai làm, kết thúc khi nào, kiểm bằng gì, cách rẻ nhất để đi tiếp. Thiếu một trong bốn thì chưa phải là chờ mà là đang kẹt.
Thử lần lượt các cách không cần xin phép, đọc kết quả ngay. Chỉ hỏi người dùng khi mọi cách còn lại đều cần họ đồng ý; hỏi một lượt, kèm đã thử gì và đề xuất.

## 5. Đọc lại và review

**Mọi task có code:** đọc trọn diff một lần so với lời người dùng. Hoàn tác hoặc nêu tên mọi thay đổi không ai yêu cầu.

**`high`:** commit cục bộ, chưa push (`operation` thì không cần commit), rồi:
1. `bash scripts/guard-readonly.sh save <id>`
2. Gọi `reviewer` với đường dẫn `.work/<id>/` và kết quả của `bash scripts/task.sh version <id>`. Không gửi lời giải thích của người làm.
3. `bash scripts/guard-readonly.sh verify <id>`. Exit khác 0: bỏ kết quả review, xem file nào đã đổi.
4. Phiên chính ghi kết quả vào `review.md`.

| Action | Khi nào | Làm gì |
|---|---|---|
| `auto-fix` | Lỗi rõ, sửa không phải bàn ý định | sửa luôn |
| `ask-user` | Cách nào cũng mất một thứ, hoặc không chắc | gom hỏi MỘT lượt mỗi vòng |
| `no-op` | Ghi nhận | không làm |

**Sửa finding:** xác nhận lỗi có thật → tìm mọi chỗ cùng loại → sửa cả nhóm bằng một thay đổi nhỏ → không hoàn tác điều người dùng đã chọn. Commit thêm với cùng ID.
Không đồng ý với finding thì nêu lý do; reviewer đổi nó thành `ask-user` hoặc bỏ. Không gửi lại cùng một `auto-fix` trên cùng commit.
Vòng sau chỉ đọc phần chênh từ commit đã đọc. Sau {{SỐ_VÒNG_REVIEW: đề xuất 3}} vòng còn lỗi: dừng và hỏi.
**Phình khỏi plan:** chạy `bash scripts/task.sh size <id>` trước mỗi vòng review. Vượt xa ước lượng của plan, hoặc mỗi vòng lại thêm máy móc plan không nêu: ngừng sửa thêm, hỏi người dùng một câu với ba lối: giao phần nhỏ dùng được, đổi sang thiết kế đơn giản hơn, hoặc làm tiếp.
Người dùng nói rõ là để nguyên finding: `bash scripts/task.sh waive <id> "<nguyên văn lời họ>"`. Không bao giờ tự ghi `pass` thay reviewer.

## 6. Báo xong

Điền `report.md`: bảng kiểm chứng, **Đã tự quyết** (điều đáng chú ý đã tự xử, để người dùng lật lại được), **Chưa làm** (không có thì ghi "Không").

**Cổng:** `bash scripts/task.sh check <id> done` phải exit 0 rồi mới báo xong. Sau đó mới ghi `pass` vào `feature_list.json` và cập nhật handoff, nếu project có các file này.
`.work/` không lên git: nghỉ giữa chừng hoặc đổi máy thì chép lời người dùng, plan, lời duyệt và bước kế vào handoff.
Push, merge, deploy: theo luật của project; không có luật thì hỏi.
