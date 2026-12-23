# Làm app mobile (Expo, iOS)

Chỉ áp dụng cho code app mobile. Đọc cùng `docs/WORKFLOW.md`. Chỉ hỗ trợ iOS simulator. Không dùng Expo Go: nó không có native module của app, nên chạy được ở đó chưa phải là app chạy được.

## Luật Expo
- Trước khi viết code đụng tới Expo hoặc React Native: xem số major của `expo` trong `package.json`, đọc `https://docs.expo.dev/versions/v<major>.0.0/`. Không có ở đó thì tìm trong `https://docs.expo.dev/llms.txt`.
- Thêm package: `npx expo install <tên>`. Không dùng `npm install <tên>`, vì dễ lấy bản lệch SDK.
- `ios/` được sinh tự động: không sửa tay, vì lần build sau sẽ xoá. Đổi phần native qua `app.json` và config plugin.
- Đổi package, `app.json` hoặc plugin xong thì chạy `node scripts/mobile.mjs build`. Script tự biết có cần build lại không.

## Cần bằng chứng gì

| Task đổi | Phải có | Lệnh |
|---|---|---|
| Không đụng code app (docs, server, test) | Không cần | |
| Code app bất kỳ | Smoke | `node scripts/mobile.mjs smoke <id>` |
| UI, việc `small` | Smoke, ảnh trên hai máy | `node scripts/mobile.mjs shot <id> <tên> <flow>` |
| UI, việc lớn hơn | Như trên, thêm flow trong `e2e/` đi qua đúng hành vi vừa đổi | `node scripts/mobile.mjs run <id> <flow>` |
| Paywall, premium, mua hàng | Risk `high`, và 5 flow: mua được, huỷ, lỗi, restore, hết hạn | `run` từng flow |

Danh sách đường dẫn app, UI, tiền nằm trong `mobile.config.json`. Bằng chứng gắn với đúng bản code: sửa code app sau khi chạy thì phải chạy lại. Vì vậy, sửa xong hết rồi hãy lấy bằng chứng.

**Ảnh.** Flow cho `shot` phải dừng ở màn hình cần xem; để tạm trong `.work/<id>/` cũng được. Chờ hiệu ứng xong (`waitForAnimationToEnd`) rồi mới kết thúc flow. Mở từng ảnh ra xem, ghi điều thấy được vào `.work/<id>/mobile/shots.md`: chữ bị cắt, nút bị che, bàn phím, khoảng trống lạ. Có ô nhập thì chụp lúc bàn phím đang mở.

**Flow Maestro.**
- Bắt đầu bằng `launchApp: { clearState: true }`, tìm phần tử bằng `testID`, không bằng toạ độ.
- Kiểm kết quả người dùng thấy, không chỉ bấm cho hết màn.
- Flow mới: phá code để thấy nó đỏ, rồi khôi phục.
- Flow đỏ thì theo mục "Check đỏ" của `docs/WORKFLOW.md`. Không thêm `optional` hay nới thời gian chờ để cho qua.

**Lỗi JS.** App in dòng `ERROR` trong lúc chạy thì flow tính là đỏ, dù mọi bước đều qua. Lỗi đã biết, không sửa được thì hỏi người dùng rồi mới thêm vào `ignoreErrors`.

## Event analytics
`docs/events.json` là danh sách chuẩn. Ở dev build, hàm gửi event in một dòng `[event] {"name":"…","props":{…}}`; script gom các dòng này khi flow chạy.
- Thêm hoặc đổi event: sửa `docs/events.json` cùng lúc. `props` là các thuộc tính bắt buộc.
- `funnel: true`: event của phễu chính, phải có ít nhất một flow kiểm số lần bắn ở mục `flows`.
- Flow đỏ khi có event lạ, thiếu thuộc tính, không bắn, hoặc bắn sai số lần.

## Mua hàng
Dev build dùng cửa hàng giả hoặc cửa hàng thử, trả được cả ba kết quả: thành công, huỷ, lỗi. Cửa hàng giả chỉ được thay lời gọi tới store; mọi bước sau đó phải là code thật. Nó phải tự tắt ở bản Release.
Các flow này không chứng minh app nối đúng với App Store. Việc đó cần mua thử trên máy thật trước khi phát hành.

## Khi bị kẹt
- Cổng 8081 bận, hoặc simulator đang bị phiên khác dùng: script nêu rõ ai đang giữ. Hai phiên không chạy chung simulator được.
- Flow đỏ ngay bước đầu, ảnh có hộp thoại "Open in …?": iOS chỉ hỏi một lần sau khi build app có `scheme`. Bấm Open rồi chạy lại.
- `scrollUntilVisible` coi phần tử nằm sau thanh nút cố định là đã thấy, nên bấm không trúng. Dùng `scroll` trước.
- Đứt mạng khi `pod install` tải thư viện: chạy `build` lại, không phải lỗi code.
- App mở ra màn trắng hoặc đỏ: đọc `.work/mobile/metro.log`.
- Xong việc: `node scripts/mobile.mjs stop`.
