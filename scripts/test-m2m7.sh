#!/usr/bin/env bash
# Kiểm templates/m2 và templates/m7 trong repo tạm, gồm các lỗi cố ý. Exit 0 = qua hết.
set -uo pipefail
K="$(cd "$(dirname "$0")/.." && pwd)"; T="$K/templates"
R=$(mktemp -d); trap 'rm -rf "$R"' EXIT; cd "$R" || exit 2
N=0; F=0
expect() { # $1=exit mong đợi $2=chuỗi phải có ('' = bỏ qua) $3=tên ca; còn lại=lệnh
  local want=$1 text=$2 name=$3 out rc; shift 3; N=$((N+1)); out=$("$@" 2>&1); rc=$?
  if [ $rc -eq "$want" ] && { [ -z "$text" ] || printf '%s' "$out" | grep -qF -- "$text"; }; then echo "✅ $name (exit $rc)"
  else F=$((F+1)); echo "❌ $name: exit $rc, cần $want${text:+, cần chuỗi '$text'}"; printf '%s\n' "$out" | sed 's/^/     /'; fi
}
set_() { awk -v k="$2:" -v v="$3" 'index($0,k)==1 {print k " " v; next} {print}' "$1" > "$1.t" && mv "$1.t" "$1"; }
put() { awk -v h="## $2" -v v="$3" '{print} $0==h {print v}' "$1" > "$1.t" && mv "$1.t" "$1"; }
git init -q .; git config user.email t@example.invalid; git config user.name t; git config commit.gpgsign false
mkdir -p docs scripts .claude/agents; cp "$T"/m5/docs/* "$T"/m7/docs/* docs/; cp "$T"/m[257]/scripts/* scripts/; cp "$T"/m5/agents/* .claude/agents/; cp "$T/m2/session-handoff.md" .
for f in docs/WORKFLOW.md .claude/agents/implementer.md; do sed -i.b 's/{{[^}]*}}/đã điền/g' "$f"; rm -f "$f.b"; done
echo '@AGENTS.md' > CLAUDE.md; cat "$T"/m[257]/AGENTS-snippet.md > AGENTS.md
L="bash scripts/loop.sh" H="bash scripts/check-handoff.sh" C="bash $K/scripts/check-harness.sh"

echo "--- vòng lặp: mở và duyệt"
expect 1 ".gitignore" "new khi .work chưa gitignore" $L new a
echo '.work/' > .gitignore; git add -A; git commit -qm init
expect 0 "" "new" $L new a
expect 1 "'check:' đang trống" "goal chưa điền" $L next a
G=.work/loop-a/goal.md; set_ $G check 'test -f xong'; put $G "Mục tiêu" "có file xong"
expect 1 "'files:' đang trống" "chưa ghi file quyết định" $L next a
set_ $G files không; set_ $G may_change xong
expect 1 "chưa được duyệt" "chưa duyệt đã chạy" $L next a
expect 1 "chưa được duyệt" "chưa duyệt đã ghi vòng" $L record a progress x y
expect 2 "thiếu lời duyệt" "duyệt không có lời" $L approve a ""
touch xong; expect 1 "đã xanh khi chưa làm gì" "duyệt khi lệnh kiểm xanh sẵn" $L approve a "chạy"; rm xong
$L approve a "chạy đi" >/dev/null
expect 0 "opus / xhigh" "vòng đầu dùng mức cao" $L status a
set_ $G max_rounds 9; expect 1 "đã đổi sau khi duyệt" "sửa goal sau khi duyệt" $L next a
set_ $G max_rounds abc; expect 1 "max_rounds là 'abc'" "giới hạn không phải số" $L next a
set_ $G max_rounds 3; set_ $G commit "tuỳ"; expect 1 "commit là" "commit ghi mơ hồ" $L next a
set_ $G commit không; $L approve a "chạy đi" >/dev/null

echo "--- vòng lặp: chạy và dừng"
expect 2 "không hợp lệ" "lời báo lạ" $L record a ok x y
$L next a >/dev/null; expect 0 "Vòng 1 đang mở" "status thấy vòng đang mở" $L status a
expect 0 "chưa tính là đạt" "báo done nhưng lệnh kiểm đỏ" $L record a done "sửa a" "lỗi ở parser"
expect 0 "sonnet / medium" "vòng sau dùng mức vừa" $L status a
expect 0 "vòng 1: lỗi ở parser" "vòng sau nhận điều đã học" $L next a
expect 0 "opus / xhigh" "sau khi kẹt dùng mức cao" $L record a stuck "sửa b" "thiếu quyền ghi"
expect 11 "hết 3 vòng" "hết số vòng" $L record a progress "sửa c" "cần thư mục tạm"
expect 11 "vòng lặp đã dừng" "ghi thêm sau khi dừng" $L record a progress z t
expect 11 "hết 3 vòng" "next sau khi dừng" $L next a
expect 0 "3" "vòng bị từ chối không được ghi" bash -c 'wc -l < .work/loop-a/state.tsv'
$L approve a "cho thêm 3 vòng" >/dev/null; expect 0 "vòng 4 (0/3" "duyệt lại thì chạy tiếp" $L status a
expect 11 "không cho thấy điều gì mới" "lặp lại điều cũ, khác hoa thường và dấu" $L record a progress "sửa d" "  Lỗi ở parser. "
$L approve a "tiếp" >/dev/null; expect 11 "không cho thấy điều gì mới" "không ghi điều đã học" $L record a progress "sửa e" ""
for w in "Không có gì mới." "chưa rõ" "none"; do $L approve a "tiếp" >/dev/null; expect 11 "không cho thấy điều gì mới" "điều mới ghi '$w'" $L record a progress x "$w"; done
$L approve a "tiếp" >/dev/null; expect 0 "không có file config" "điều mới bắt đầu bằng 'không có'" $L record a stuck x "không có file config"; expect 11 "kẹt hai vòng" "kẹt hai vòng liền" $L record a stuck x "điều 2"
$L approve a "tiếp" >/dev/null; touch xong; expect 10 "DONE" "đạt mục tiêu" $L record a progress x "điều 3"
expect 10 "DONE" "hỏi lại sau khi đạt" $L next a
expect 0 "" "đạt thì có dấu done" test -f .work/loop-a/done.md

mk() { $L new "$1" >/dev/null; local g=.work/loop-$1/goal.md; set_ $g check "$2"; set_ $g files không; put $g "Mục tiêu" "x"; [ -z "${3:-}" ] || set_ $g "$3" "$4"; LOOP_MINUTE=${M:-60} $L approve "$1" ok; }
mk s 'test -f s1' pass_streak 2 >/dev/null; touch s1; expect 0 "chỉ kiểm lại" "xanh 1/2 lần" $L record s done x y
expect 10 "2 lần liên tiếp" "xanh 2/2, không cần điều mới" $L record s progress "kiểm lại" ""
mk t 'test -f t1' >/dev/null; $L next t >/dev/null; set_ .work/loop-t/approval.md at $(( $(date +%s) - 7300 ))
touch t1; expect 10 DONE "hết giờ nhưng vòng đang mở vẫn được kiểm" $L record t done x y
mk t2 false >/dev/null; set_ .work/loop-t2/approval.md at $(( $(date +%s) - 7300 )); expect 11 "hết 120 phút" "hết giờ" $L next t2
expect 11 "vòng lặp đã dừng" "hết giờ thì không ghi vòng chưa mở" $L record t2 done x y
expect 1 "không dùng được (exit 127" "duyệt lệnh kiểm không tồn tại" mk k lenh-khong-co
mk k2 'if [ -f hong ]; then lenh-khong-co; else false; fi' >/dev/null; touch hong; expect 11 "không chạy được" "lệnh kiểm hỏng giữa chừng" $L record k2 progress x y
M=1 expect 1 "exit 124" "duyệt lệnh kiểm bị treo" mk h0 'sleep 78' check_minutes 1
mk h 'if [ -f treo ]; then sleep 77 & sleep 77; else false; fi' check_minutes 1 >/dev/null; touch treo
S=$SECONDS; expect 11 "quá 1 phút" "lệnh kiểm treo" env LOOP_MINUTE=1 bash scripts/loop.sh record h progress x y
expect 0 "" "dừng lệnh treo trong 10 giây" test $((SECONDS-S)) -le 10
expect 1 "" "không sót tiến trình con" pgrep -f '^sleep 7[78]$'
mk q 'grep -q "a b" "có dấu.txt" && [ $(( 1 + 1 )) = 2 ]' >/dev/null; echo 'a b' > "có dấu.txt"; expect 10 DONE "lệnh kiểm có dấu nháy và dấu cách" $L record q progress x y
expect 0 "" "chạy từ thư mục con" bash -c 'cd docs && bash ../scripts/loop.sh new t3'

echo "--- vòng lặp: báo đạt sai, bị ngắt"
mk p 'false | tail -1' >/dev/null; expect 0 "chưa tính là đạt" "lệnh kiểm đỏ bị che bởi | tail" $L record p done x y
echo 'exit 1' > k.sh; expect 1 "'k.sh' nhưng" "lệnh kiểm dùng file chưa khai" mk f 'bash ./k.sh'
set_ .work/loop-f/goal.md files k.sh; $L approve f ok >/dev/null; expect 0 "File bị khoá: k.sh" "duyệt nêu file bị khoá" $L approve f ok
expect 0 "Không file nào bị khoá" "duyệt khi không khoá gì" $L approve p ok
expect 0 CONTINUE "file quyết định đã khoá" $L next f
echo 'exit 0' > k.sh; expect 1 "đã đổi sau khi duyệt" "đổi script kiểm sau khi duyệt" $L record f done x y
set_ .work/loop-f/goal.md files không; set_ .work/loop-f/goal.md may_change k.sh; echo 'exit 1' > k.sh; $L approve f ok >/dev/null
echo 'exit 0' > k.sh; expect 10 DONE "file phải sửa nằm ở may_change" $L record f done x y
mk i false max_rounds 2 >/dev/null; $L next i >/dev/null; expect 0 "bị ngắt" "mở vòng mới khi vòng cũ chưa ghi" $L next i
expect 11 "hết 2 vòng" "vòng bị ngắt vẫn được đếm" $L next i
mk r 'exit 130' >/dev/null; expect 0 "exit 130" "lệnh kiểm tự trả 130 vẫn được ghi" $L record r progress x y
mk n 'if [ -f cham ]; then sleep 79; else false; fi' >/dev/null; $L next n >/dev/null; touch cham
bash scripts/loop.sh record n progress x y > n.log 2>&1 & NP=$!
for i in $(seq 50); do pgrep -f '^sleep 79$' >/dev/null && break; sleep 0.1; done
for c in "status n" "next n" "record n progress x y"; do expect 1 "Đang chạy lệnh kiểm" "đang kiểm mà gọi ${c%% *}" $L $c; done
S=$SECONDS; kill -TERM $NP; wait $NP; NR=$?; expect 0 "" "SIGTERM thì dừng ngay, exit 1" test "$NR $((SECONDS-S<5))" = "1 1"
expect 1 "" "SIGTERM không để sót lệnh kiểm" pgrep -f '^sleep 79$'
expect 0 "Bị ngắt" "có báo bị ngắt" cat n.log
perl -e '$SIG{INT}="DEFAULT"; exec @ARGV' bash scripts/loop.sh record n progress x y > n.log 2>&1 & NP=$!
for i in $(seq 50); do pgrep -f '^sleep 79$' >/dev/null && break; sleep 0.1; done
kill -INT $NP; wait $NP; expect 0 "Bị ngắt" "SIGINT cũng báo bị ngắt" cat n.log
expect 1 "" "SIGINT không để sót lệnh kiểm" pgrep -f '^sleep 79$'
echo 999999 > .work/loop-n/checking
rm cham; expect 0 "Vòng 1:" "ghi lại được vòng vừa bị ngắt" $L record n progress x y

echo "--- biên bản bàn giao"
rm -rf .work; expect 1 "thiếu ngày" "biên bản chưa điền ngày" $H
TODAY=$(date +%Y-%m-%d)
for d in 2026-99-99 2026-02-30 2999-01-01; do set_ session-handoff.md updated $d; expect 1 "ngày sai" "ngày $d" $H; done
set_ session-handoff.md updated 2020-01-01; expect 1 "cũ hơn commit" "biên bản cũ hơn commit gần nhất" $H
set_ session-handoff.md updated $TODAY; expect 0 PASS "biên bản mới, không có việc" $H
cp session-handoff.md ok0.md
c() { GIT_COMMITTER_DATE="$1T12:00:00" git commit -q "${@:2}"; }
git checkout -q -b ngay; set_ session-handoff.md updated 2030-01-01; Y=$(perl -MPOSIX -e 'print strftime("%Y-%m-%d",localtime(time-86400))')
set_ session-handoff.md updated $Y; git add session-handoff.md; c $TODAY -m "bien ban"; expect 0 PASS "biên bản viết trước nửa đêm, commit sau" $H
git commit -q --allow-empty -m rong; expect 0 PASS "commit rỗng không làm biên bản cũ đi" $H
echo z > moi.txt; git add moi.txt; c $TODAY -m viec; expect 1 "cũ hơn commit" "có việc mới sau biên bản" $H
git checkout -q -; git branch -qD ngay; cp ok0.md session-handoff.md
awk '$0=="Chưa có việc nào" {print "Chạy lại test f10"; next} {print}' ok0.md > ok.md
back() { cp ok.md session-handoff.md; }; back
bash scripts/task.sh new f1 feature >/dev/null; bash scripts/task.sh new f10 small >/dev/null
expect 1 "'f1' đang mở" "bỏ sót task đang mở" $H
put session-handoff.md "Việc đang làm" '- `f10`: đang sửa'; expect 1 "'f1' đang mở" "f10 không che được f1" $H
put session-handoff.md "Việc đang làm" '- f1-đang viết plan'; expect 0 PASS "đủ task, id dính chữ có dấu" $H
cp ok0.md session-handoff.md; put session-handoff.md "Việc đang làm" '- f1, f10'; expect 1 "Bước kế tiếp chưa có việc" "còn task mở mà không có bước kế" $H
back; put session-handoff.md "Việc đang làm" '- f1: đang chờ Apple duyệt; f10'; expect 1 "bảng Đang chờ trống" "chờ ghi trong Việc đang làm" $H
back; put session-handoff.md "Việc đang làm" '- f1: sửa màn hình chờ; f10'; expect 0 PASS "chữ 'chờ' không phải là đang chờ" $H
wk() { back; put session-handoff.md "Việc đang làm" "- f1, f10: $1"; }
for w in "đang đợi Apple duyệt" "bị chặn, Apple chưa trả lời" "waiting for Apple" "gửi rồi, chờ duyệt plan"; do wk "$w"; expect 1 "bảng Đang chờ trống" "chờ: $w" $H; done
for w in "sửa trạng thái pending của đơn hàng" "thêm trạng thái chờ xử lý cho đơn" "sửa WaitingRoom" "sửa lỗi user bị chặn vẫn vào được" "không còn chờ ai"; do wk "$w"; expect 0 PASS "không phải chờ: $w" $H; done
touch .work/f1/done.md; back; put session-handoff.md "Việc đang làm" '- xong f10.'; expect 0 PASS "task đã xong không cần ghi" $H
row() { awk -v v="$1" '{print} /^\|---/ {print v}' ok.md > session-handoff.md; put session-handoff.md "Việc đang làm" '- f10'; }
row '| duyệt App Store | Apple | | | |'; expect 1 "mới có 2 cột" "chờ không nêu khi nào xong" $H
row '| duyệt App Store | ? | có mail | App Store Connect | làm tiếp f10 |'; expect 1 "mới có 4 cột" "chờ không biết ai" $H
row '| duyệt App Store | Apple | chưa rõ | Không biết | làm tiếp f10 |'; expect 1 "mới có 3 cột" "cột ghi chưa rõ" $H
row '| duyệt App Store | Apple | có mail duyệt | App Store Connect | làm tiếp f10 |'; expect 0 PASS "chờ có chủ" $H
row '  | duyệt App Store | Apple | có mail duyệt | App Store Connect | làm tiếp f10'; expect 0 PASS "dòng thụt đầu, thiếu dấu | cuối" $H
grep -v '^| Chờ gì' session-handoff.md > t.md; mv t.md session-handoff.md; expect 1 "thiếu dòng tiêu đề" "bảng mất dòng tiêu đề" $H
w() { back; put session-handoff.md "Việc đang làm" '- f10'; put session-handoff.md "Đang chờ" "$1"; }
w "đang chờ Apple"; expect 1 "không nằm trong bảng" "chờ viết suông" $H
w "Không rõ khi nào Apple duyệt"; expect 1 "không nằm trong bảng" "câu bắt đầu bằng Không" $H
w "- Không có."; expect 0 PASS "gạch đầu dòng Không có" $H
back; put session-handoff.md "Việc đang làm" '- f10'; grep -v '^## Đang chờ' session-handoff.md > t.md; mv t.md session-handoff.md; expect 1 "thiếu mục '## Đang chờ'" "xoá mục Đang chờ" $H
grep -v '^## Bước kế' ok.md > session-handoff.md; expect 1 "Bước kế tiếp" "thiếu bước kế tiếp" $H
rm session-handoff.md; expect 1 "thiếu session-handoff.md" "không có biên bản" $H

echo "--- check-harness"
back; rm -rf .work; rm ok.md ok0.md; expect 0 PASS "harness có M2, M5, M7" $C
mv docs/WORKFLOW.md w; expect 1 "M7 cần M5" "M7 không có M5" $C; mv w docs/WORKFLOW.md
cat "$T"/m5/AGENTS-snippet.md > AGENTS.md; expect 1 "Session Handoff" "AGENTS.md thiếu luật bàn giao" $C
expect 1 "docs/LOOP.md (dán" "AGENTS.md thiếu con trỏ vòng lặp" $C
echo "---"; [ $F -eq 0 ] && echo "PASS: $N ca" || { echo "FAIL: $F/$N ca"; exit 1; }
