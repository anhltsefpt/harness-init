#!/usr/bin/env bash
# Kiểm templates/m5/scripts/story.py cùng task.sh trong repo tạm. Exit 0 = qua hết.
set -uo pipefail
K="$(cd "$(dirname "$0")/.." && pwd)"; T="$K/templates"
P=$(cd "$(mktemp -d)" && pwd -P); trap 'cd /; rm -rf "$P"' EXIT
N=0; F=0
expect() { # $1=exit mong đợi $2=chuỗi phải có $3=tên ca; còn lại=lệnh
  local want=$1 text=$2 name=$3 out rc; shift 3; N=$((N+1)); out=$("$@" 2>&1); rc=$?
  if [ $rc -eq "$want" ] && { [ -z "$text" ] || printf '%s' "$out" | grep -qF -- "$text"; }; then echo "✅ $name (exit $rc)"
  else F=$((F+1)); echo "❌ $name: exit $rc, cần $want${text:+, cần chuỗi '$text'}"; printf '%s\n' "$out" | sed 's/^/     /'; fi
}
put() { awk -v h="## $2" -v v="$3" '{print} $0==h {print v}' "$1" > "$1.t" && mv "$1.t" "$1"; }
status() { python3 -c 'import json,sys;print({f["id"]:f for f in json.load(open("feature_list.json"))["features"]}[sys.argv[1]].get(sys.argv[2],""))' "$1" "$2"; }
cd "$P" || exit 2; git init -q .; git config user.email t@example.invalid; git config user.name t; git config commit.gpgsign false
mkdir -p scripts docs; cp "$T"/m5/scripts/* scripts/; cp "$T"/m5/docs/* docs/; echo '.work/' > .gitignore; echo ok > plan.txt; echo ok > shop.txt; echo ok > cook.txt
S="python3 scripts/story.py" K5="bash scripts/task.sh"
open_() { $K5 new "$1" feature >/dev/null; for h in "Lời người dùng" "Xong khi" "Pre-flight"; do put ".work/$1/task.md" "$h" x; done; echo plan > ".work/$1/plan.md"
  for h in "Kiểm chứng" "Đã tự quyết" "Chưa làm"; do put ".work/$1/report.md" "$h" x; done; $K5 approve "$1" "làm đi" >/dev/null; }

echo "--- repo không có story"
git add -A; git commit -qm init
expect 2 "story.py list" "gọi sai" $S
expect 1 "chưa có story" "list khi không có feature_list" $S list
open_ a; expect 0 PASS "không có feature_list thì như cũ" $K5 check a build
echo '{"features":[{"id":"old","name":"x","description":"y","status":"not-started"}]}' > feature_list.json
expect 0 PASS "feature kiểu cũ thì như cũ" $K5 check a done

echo "--- danh sách"
cat > feature_list.json <<'J'
{"features":[
 {"id":"plan","story":"Tôi muốn xem thực đơn để khỏi nghĩ","description":"mở app thấy 5 món","check":"grep -q ok plan.txt","status":"not-started"},
 {"id":"shop","story":"Tôi muốn đi chợ một lượt","description":"đánh dấu hết","check":"echo {task} > .work/who; grep -q ok shop.txt","status":"not-started"},
 {"id":"cook","story":"Tôi muốn nấu món tối nay","description":"tới bước cuối","check":"grep -q ok cook.txt","status":"not-started"}],"ignore":["shots"]}
J
open_ plan; expect 1 "chưa được duyệt" "làm khi danh sách chưa duyệt" $K5 check plan build
expect 2 "thiếu lời" "duyệt không lời" $S approve " "
sed -i.b 's/"check":"grep -q ok cook.txt"/"check":""/' feature_list.json; expect 1 "'cook' thiếu 'check'" "story thiếu lệnh kiểm" $S approve "ok"; mv feature_list.json.b feature_list.json
expect 0 "3 story" "duyệt danh sách" $S approve "ok danh sách"
expect 0 "Kế tiếp: plan" "list" $S list
open_ lac; expect 1 "chưa gắn với story" "task lạc, không thuộc story nào" $K5 check lac build
sed -i.b '1s/^/story: không\n/' .work/lac/task.md; expect 1 "chưa gắn với story" "không thuộc story mà thiếu lý do" $K5 check lac build
sed -i.b 's/^story: không$/story: không, nâng cấp thư viện/' .work/lac/task.md; expect 0 PASS "không thuộc story, có lý do" $K5 check lac build

echo "--- một story"
expect 0 PASS "bắt đầu story đầu" $K5 check plan build
[ "$(status plan status)" = doing ]; expect 0 "" "ghi trạng thái doing" test $? -eq 0
expect 1 "chưa chạy" "done khi chưa verify" $K5 check plan done
echo hỏng > plan.txt; expect 1 "story đỏ" "verify đỏ" $S verify plan; expect 1 "plan đỏ" "done khi story đỏ" $K5 check plan done
echo ok > plan.txt; expect 0 "1 story chạy được" "verify xanh" $S verify plan
expect 1 "chưa qua cổng done" "nhận khi chưa xong" $S accept plan "ok"
expect 0 PASS "done" $K5 check plan done
open_ shop; expect 1 "'plan' chưa xong hoặc chưa được người dùng bấm thử" "sang story sau khi chưa ai thử" $K5 check shop build
echo "ok 2" > plan.txt; expect 1 "code đã đổi" "nhận bản khác bản đã kiểm" $S accept plan "ok"
$S verify plan >/dev/null; expect 2 "không có story" "nhận story lạ" $S accept xyz "ok"
expect 0 "Kế tiếp: shop" "người dùng nhận" $S accept plan "chạy ngon"
[ "$(status plan status)/$(status plan accepted)" = "pass/chạy ngon" ]; expect 0 "" "ghi pass và lời người dùng" test $? -eq 0

echo "--- story cũ không được hỏng"
expect 0 PASS "bắt đầu story hai" $K5 check shop build
echo hỏng > plan.txt; expect 1 "1/2 story đỏ" "story mới làm hỏng story cũ" $S verify shop; expect 1 "plan đỏ" "done khi story cũ hỏng" $K5 check shop done
echo ok > plan.txt; expect 0 "2 story chạy được" "cả hai xanh" $S verify shop
expect 0 "" "thay {task} bằng id" grep -qx shop .work/who
expect 0 "đã xanh ở bản này" "không chạy lại khi code chưa đổi" $S verify shop
mkdir -p shots; echo x > shots/a.png; echo x > ghi.md; expect 0 PASS "đổi .md và thư mục ignore vẫn còn hiệu lực" $K5 check shop done
echo x > moi.txt; expect 1 "chưa chạy ở bản code hiện tại" "đổi code sau verify" $K5 check shop done; rm moi.txt
sed -i.b 's/grep -q ok shop.txt/true/' feature_list.json; expect 1 "shop chưa chạy" "đổi lệnh kiểm sau verify" $K5 check shop done; mv feature_list.json.b feature_list.json
sed -i.b 's/đánh dấu hết/đánh dấu một nửa/' feature_list.json; open_ cook; expect 1 "đã đổi sau khi duyệt" "đổi nội dung story sau khi duyệt" $K5 check cook build; mv feature_list.json.b feature_list.json

echo "--- làm liền nhiều story"
$K5 check shop done >/dev/null
expect 1 "'shop' chưa xong" "chưa cho làm liền" $K5 check cook build
expect 2 "từ 1 tới 99" "số sai" $S batch 0 "ok"
expect 0 "thêm 1 story" "cho làm liền 1" $S batch 1 "cứ làm qua đêm"
expect 0 PASS "làm tiếp dù chưa ai thử" $K5 check cook build
expect 0 "" "chạy lại cổng build không tốn lượt" $K5 check cook build
expect 0 "3 story" "verify đủ ba" $S verify cook; $K5 check cook done >/dev/null; $K5 check shop done >/dev/null
expect 0 "" "nhận story hai sau đêm" $S accept shop "ok"; expect 0 "✅ cook" "nhận story ba" $S accept cook "ok"

echo "--- check-harness"
mkdir -p .claude/agents; cp "$T"/m5/agents/* .claude/agents/; sed -i.b 's/{{[^}]*}}/x/g' .claude/agents/*.md docs/*.md; rm -f .claude/agents/*.b docs/*.b *.b; cp "$T/m5/AGENTS-snippet.md" AGENTS.md
expect 0 PASS "harness có story đang dùng" bash "$K/scripts/check-harness.sh" --in-use
sed -i.b 's/"check": "grep -q ok plan.txt"/"check": ""/' feature_list.json; expect 1 "story thiếu" "story thiếu lệnh kiểm" bash "$K/scripts/check-harness.sh" --in-use
echo "---"; [ $F -eq 0 ] && echo "PASS: $N ca" || { echo "FAIL: $F/$N ca"; exit 1; }
