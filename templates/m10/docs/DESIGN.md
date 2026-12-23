# Design

Chỉ cho app mobile. Đọc cùng `docs/WORKFLOW.md` và `docs/MOBILE.md`.

## Hướng của app này
{{Một hoặc hai câu: ý tưởng riêng của app, và màn nào thể hiện rõ nhất}}

- **Bản vẽ đã chọn:** `{{design/directions/index.html, hướng nào}}`
- **Người dùng thích:** {{app mẫu, và thích điều gì}}
- **Người dùng ghét:** {{app mẫu, và ghét điều gì}}
- **Màu:** {{màu chủ đạo; màu phụ và chỗ được dùng}}
- **Chữ:** {{font tiêu đề, font nội dung}}
- **Icon:** {{tên bộ, kiểu nét}}
- **Hình:** {{ảnh thật, minh hoạ, lấy từ đâu}}

Giá trị chính xác nằm trong file theme, không chép lại ở đây.

## Chọn hướng (một lần cho mỗi app)
1. **Tìm mẫu.** Lấy 4–6 app thật, phong cách khác hẳn nhau, trên Mobbin; không có Mobbin thì xin người dùng ảnh. Xếp thành một trang, ghi điểm hay và điểm dở của từng app. Hỏi cả app nào **ghét**.
2. **Vẽ 2–3 hướng.** Mỗi hướng gồm onboarding, màn chính, paywall. Khác nhau cả **bố cục và ý tưởng**, không chỉ đổi màu. HTML đúng cỡ iPhone, chữ và số liệu thật, ảnh thật có giấy phép.
3. **Đặt 3–4 bộ icon cạnh nhau**, vẽ đúng các icon app cần. Tra trên Iconify trước, vì có bộ thiếu icon cơ bản. Lucide chỉ dùng khi người dùng tự chọn.
4. **Tự xem ảnh chụp bản vẽ và sửa** trước khi đưa: chữ chạm mép, nút chìm vào ảnh, ảnh lặp lại.
5. Người dùng chọn xong thì điền mục trên và file theme.

## Storyboard (trước khi code mỗi tính năng)
Bản vẽ từng màn không cho thấy thiếu màn nào và bấm xong thì đi đâu. Vì vậy, duyệt cả luồng trước, rồi mới vẽ kỹ từng màn.

1. **Viết danh sách khung bằng chữ** trước: tên khung, người dùng làm gì, đi tới khung nào. Đưa họ sửa; sửa chữ rẻ hơn sửa hình.
2. **Vẽ mọi khung lên một trang** `design/storyboard/<tên>.html`, xếp theo thứ tự đi, có mũi tên, ghi nút nào dẫn tới đâu. Màn đã có thì dùng ảnh app thật. Màn mới vẽ phác là đủ.
3. Phải có khung cho: lối vào tính năng, lần đầu dùng, làm sai hoặc lỗi, kết thúc, và chỗ quay về. Khung nào không cần thì nói với họ là bỏ và vì sao.
4. Mỗi khung là một thẻ có `data-frame`. Script báo đỏ khi có khung cụt đường, khung mồ côi, hoặc nút dẫn tới khung không có:
   `<figure data-frame="play" data-to="result home">`; khung mà luồng dừng ở đó thì ghi `data-end`.
5. Họ duyệt: `node scripts/design.mjs board <id> <file> "<lời họ>"`. Chưa có dòng này thì `task.sh check <id> build` không cho code.

Một storyboard dùng được cho nhiều story. Không có màn mới và không đổi luồng thì `noboard <id> "<vì sao>"`.
**Đang code mà thấy cần thêm khung:** dừng, thêm vào storyboard, cho họ xem, chạy `board` lại. Không tự thêm màn rồi báo sau.

## Khi nào phải hỏi người dùng

| Việc | Phải làm |
|---|---|
| Tính năng mới, hoặc đổi luồng đi | Duyệt storyboard trước, theo mục trên |
| Sửa nhỏ trên màn có sẵn (`small`) | Tự làm. Gửi ảnh trước và sau |
| Màn mới, hoặc đổi bố cục | Vẽ 2–3 phương án, người dùng chọn: `node scripts/design.mjs pick <id> <file bản vẽ> "<lời họ>"`. Rồi mới code |
| Như trên, ở màn quan trọng | Thêm: gửi ảnh app thật, họ đồng ý: `node scripts/design.mjs accept <id> "<lời họ>"` |
| Việc lớn nhưng bố cục giữ nguyên | `node scripts/design.mjs same <id> "<vì sao>"` |

Người dùng vắng mặt thì dừng ở bản vẽ và làm việc khác. Không tự chọn thay.

## Trước khi vẽ một màn
Ghi vào `plan.md`: người dùng vào màn này để làm **một** việc gì, và nút chính là nút nào.
- Một nút chính, thấy được mà không phải cuộn, kể cả trên máy nhỏ. Nút ghi đúng điều sẽ xảy ra.
- Chữ ngắn, dễ hiểu. Câu nào bỏ đi mà người dùng vẫn hiểu thì bỏ.
- Nút phụ chia bậc theo độ cần: lối thoát ("Not now") là chữ màu chủ đạo ngay dưới nút chính; việc hiếm dùng (Restore, Terms) là chữ nhỏ màu nhạt dưới cùng. Không xếp chúng ngang hàng, cùng cỡ với nội dung.
- Vùng bấm từ 44 điểm. Bàn phím không che thứ cần xem.

## Dấu hiệu "AI làm"
Không dùng, trừ khi bản vẽ người dùng chọn có nó:
- Nền chuyển màu mờ, thẻ tô màu nhạt, nhiều màu nhấn cùng lúc, hoặc toàn xám trắng đen.
- Màn nào cũng là thẻ trắng bo góc xếp chồng.
- Emoji, icon lấp lánh, tên lửa, tia sét. Icon trong ô tròn màu nhạt đứng đầu mỗi dòng.
- In đậm không có lý do. Bo tròn mọi thứ như viên thuốc.
- Nhãn nhỏ viết hoa trên tiêu đề, dấu chấm giữa nối thông tin, mũi tên sau chữ trên nút.

Màu trạng thái (tốt, cảnh báo, lỗi) chỉ dùng để báo trạng thái.

## Script chặn gì
`node scripts/design.mjs lint` đỏ khi file giao diện:
- tự ghi màu, cỡ chữ, font, bo góc, hoặc khoảng cách không có trong theme;
- import icon ngoài gói đã chốt; dùng emoji, icon sáo mòn, hoặc chuyển màu;
- có nút bấm không ra gì (thiếu `onPress`);
- theme có chữ nhỏ hơn 13, quá nhiều cỡ chữ hoặc kiểu bo góc.

Cần ngoại lệ thì hỏi người dùng, rồi thêm vào `allow` trong `design.config.json`: `{"file": "…", "rule": "…", "why": "…"}`.

## Người xem lần đầu
Có `pick` thì sau khi chụp ảnh (`mobile.mjs shot`), giao **chỉ đường dẫn ảnh** cho subagent `first-look`. Không kể màn đó để làm gì. Chép ảnh sang tên trung tính (`1.png`, `2.png`) và xáo thứ tự trước, vì tên như `paywall-main.png` đã lộ đáp án. Lưu câu trả lời vào `.work/<id>/look.md`, đổi lại đúng tên ảnh gốc, rồi so với mục đích trong `plan.md`:
- Nói sai mục đích, hoặc chọn sai nút: sửa màn, chụp và hỏi lại bằng một agent mới.
- Nói đúng: `node scripts/design.mjs look <id>`.

Agent này bắt được màn rối, không thay được người thật. Trước bản phát hành lớn, nhắc người dùng cho 3–5 người dùng thử.
