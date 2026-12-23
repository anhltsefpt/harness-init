#!/usr/bin/env bash
# Kiểm templates/m5 trong một repo tạm: ca đúng phải exit 0, từng lỗi cố ý phải exit 1. Exit 0 = qua hết.
set -uo pipefail
K="$(cd "$(dirname "$0")/.." && pwd)"; T="$K/templates/m5"
R=$(mktemp -d); trap 'rm -rf "$R"' EXIT; cd "$R" || exit 2
N=0; F=0
expect() { # $1=exit mong đợi $2=chuỗi phải có trong output ('' = bỏ qua) $3=tên ca; còn lại=lệnh
  local want=$1 text=$2 name=$3 out rc; shift 3; N=$((N+1)); out=$("$@" 2>&1); rc=$?
  if [ $rc -eq "$want" ] && { [ -z "$text" ] || printf '%s' "$out" | grep -qF -- "$text"; }; then echo "✅ $name (exit $rc)"
  else F=$((F+1)); echo "❌ $name: exit $rc, cần $want${text:+, cần chuỗi '$text'}"; printf '%s\n' "$out" | sed 's/^/     /'; fi
}
put() { awk -v h="## $2" -v v="$3" '{print} $0==h {print v}' "$1" > "$1.t" && mv "$1.t" "$1"; }
set_() { awk -v k="$2:" -v v="$3" 'index($0,k)==1 {print k " " v; next} {print}' "$1" > "$1.t" && mv "$1.t" "$1"; }
brief() { put "$1/task.md" "Lời người dùng" "Thêm nút xuất CSV"; put "$1/task.md" "Xong khi" "- Bấm nút thì tải về file"; put "$1/task.md" "Pre-flight" "- npm test: exit 0"; }
report() { put "$1/report.md" "Kiểm chứng" "| a | b | ✅ |"; put "$1/report.md" "Đã tự quyết" "Không"; put "$1/report.md" "Chưa làm" "Không"; }

git init -q .; git config user.email t@example.invalid; git config user.name t; git config commit.gpgsign false
mkdir -p docs scripts .claude/agents src; cp "$T"/docs/* docs/; cp "$T"/scripts/* scripts/; cp "$T"/agents/* .claude/agents/
echo x > src/a.txt; echo '# A' > AGENTS.md; echo '@AGENTS.md' > CLAUDE.md
S="bash scripts/task.sh" G="bash scripts/guard-readonly.sh"

expect 1 ".gitignore" "new khi .work chưa gitignore" $S new f1 feature
echo '.work/' > .gitignore; cat "$T/AGENTS-snippet.md" >> AGENTS.md; git add -A; git commit -qm init

echo "--- feature"
expect 0 "" "new feature" $S new f1 feature
expect 1 "đã có" "new trùng id" $S new f1 feature
expect 1 "Lời người dùng" "lời người dùng trống" $S check f1 build
brief .work/f1
expect 1 "đang trống" "duyệt plan rỗng" $S approve f1 "ok"
printf '## Đề xuất\nThêm nút\n' > .work/f1/plan.md
expect 1 "chưa được duyệt" "code khi plan chưa duyệt" $S check f1 build
expect 2 "thiếu lời duyệt" "duyệt không có lời" $S approve f1 " "
expect 0 "" "duyệt" $S approve f1 'ok, làm đi'
expect 0 PASS "feature đủ điều kiện build" $S check f1 build
echo "- thêm bước" >> .work/f1/plan.md
expect 1 "đã đổi sau khi được duyệt" "plan đổi sau khi duyệt" $S check f1 build
$S approve f1 'ok bản mới' >/dev/null
expect 1 "Chưa làm" "báo xong khi report trống" $S check f1 done
report .work/f1
expect 0 PASS "feature xong" $S check f1 done
row() { printf '| check | commit | loại | bằng chứng | điều mới thấy |\n|---|---|---|---|---|\n%s\n' "$1" > .work/f1/checks.md; }
row '| test a | abc | chắc do mạng | log | |'; expect 1 "checks.md" "check đỏ sai loại" $S check f1 done
row '| test a | abc | `own-regression` | | |'; expect 1 "bằng chứng" "check đỏ thiếu bằng chứng" $S check f1 done
row '| test a | grep x | abc | `own-regression` | log dòng 3 | thiếu null |'; expect 0 PASS "check đỏ ghi đủ, tên có dấu |" $S check f1 done
awk '{printf "%s\r\n",$0}' .work/f1/task.md > .work/f1/t && mv .work/f1/t .work/f1/task.md
expect 0 PASS "task.md xuống dòng kiểu CRLF" $S check f1 done
expect 0 PASS "chạy từ thư mục con" bash -c 'cd src && bash ../scripts/task.sh check f1 done'

echo "--- bug"
$S new b1 bug >/dev/null; brief .work/b1
expect 1 "reproduced" "sửa bug chưa tái hiện" $S check b1 build
set_ .work/b1/repro.md reproduced no
expect 1 "chưa được duyệt" "không tái hiện được, chưa hỏi" $S check b1 build
$S approve b1 "cứ sửa" >/dev/null; expect 0 PASS "không tái hiện được, người dùng vẫn muốn sửa" $S check b1 build
set_ .work/b1/repro.md reproduced yes
expect 1 "command" "yes nhưng thiếu lệnh" $S check b1 build
set_ .work/b1/repro.md command "npm test -- a"; expect 0 PASS "bug đã tái hiện" $S check b1 build

echo "--- small, refactor"
expect 2 "small" "small đi cùng rủi ro cao" $S new s0 small high
$S new s1 small >/dev/null; put .work/s1/task.md "Lời người dùng" "đổi Lưu thành Xong"
expect 1 "skip_plan_because" "small thiếu lý do" $S check s1 done
set_ .work/s1/task.md skip_plan_because "nút ở src/a.txt"
expect 1 "verified" "small chưa kiểm" $S check s1 done
set_ .work/s1/task.md verified "mở màn Cài đặt, thấy Xong"
expect 0 "1" "small chỉ tạo 1 file" bash -c 'ls .work/s1 | wc -l'
expect 0 PASS "small chỉ cần 3 dòng" $S check s1 done
mkdir -p scripts/gates; printf 'echo "cổng nhận $1"; exit 1\n' > scripts/gates/x.sh
expect 1 "cổng nhận s1" "cổng thêm chưa đạt" $S check s1 done
echo 'exit 0' > scripts/gates/x.sh; expect 0 PASS "cổng thêm đạt" $S check s1 done; rm -r scripts/gates
expect 0 "" "xong thì có dấu done" test -f .work/s1/done.md
$S check s1 done >/dev/null; $S check f1 done >/dev/null; $S check f1 build >/dev/null; expect 1 "" "mở lại task thì mất dấu done" test -f .work/f1/done.md
set_ .work/s1/task.md risk high; expect 1 "small" "small bị đổi thành rủi ro cao" $S check s1 done
expect 1 "" "không còn đạt thì mất dấu done" test -f .work/s1/done.md
$S new r1 refactor >/dev/null; brief .work/r1
expect 1 "guard_checks" "refactor thiếu check bảo vệ" $S check r1 build

echo "--- operation: review và duyệt trước khi chạy"
$S new o1 operation >/dev/null; brief .work/o1
expect 1 "command" "ops.md trống" $S check o1 build
for k in target dry_run rollback; do set_ .work/o1/ops.md $k "x"; done
echo 'delete 3' > src/del.sh; set_ .work/o1/ops.md command '"bash" ./src/del.sh;'; set_ .work/o1/ops.md files "không"
rv() { set_ .work/o1/review.md files_ok yes; set_ .work/o1/review.md verdict "$1"; set_ .work/o1/review.md reviewed "$($S version o1)"; }
expect 1 "người dùng phải thấy" "duyệt trước khi review" $S approve o1 "xoá đi"
expect 1 "files_ok" "reviewer chưa xác nhận đủ file" $S check o1 build
expect 1 "'src/del.sh' nhưng" "lệnh dùng file chưa khai" $S check o1 build
set_ .work/o1/ops.md files "src/khong-co.sh"; expect 1 "không thấy file" "khai file không tồn tại" $S check o1 build
set_ .work/o1/ops.md files "src/del.sh"; rv pass; $S approve o1 "xoá đi" >/dev/null
expect 0 PASS "đã review và duyệt" $S check o1 build
echo 'delete ALL' > src/del.sh; expect 1 "đã đổi sau khi" "đổi script sau khi duyệt" $S check o1 build
echo 'delete 3' > src/del.sh; expect 0 PASS "trả script về như cũ" $S check o1 build
set_ .work/o1/ops.md target "bảng khác"; expect 1 "reviewed" "đổi phạm vi sau khi review" $S start o1
expect 1 "chưa đọc bản" "waive bản operation chưa review" bash -c "sed -i.b 's/^verdict:.*/verdict: revise/' .work/o1/review.md; $S waive o1 kệ"
rv pass; $S approve o1 "ok" >/dev/null; report .work/o1
expect 1 "chưa có dấu" "báo xong khi chưa chạy" $S check o1 done
expect 0 PASS "start" $S start o1
expect 1 "đã được chạy" "chạy lần hai bằng lời duyệt cũ" $S start o1
expect 0 PASS "operation xong" $S check o1 done
$S start o1 >/dev/null; expect 0 "" "start bị từ chối thì vẫn là đã xong" test -f .work/o1/done.md
expect 2 "không dùng start" "start với loại khác" $S start f1
rm src/del.sh

echo "--- rủi ro cao"
$S new h1 bug high >/dev/null; brief .work/h1; report .work/h1; set_ .work/h1/repro.md reproduced yes; set_ .work/h1/repro.md command x
expect 1 "verdict" "chưa review" $S check h1 done
expect 1 "verdict: revise" "bỏ qua finding khi chưa review" $S waive h1 "kệ"
set_ .work/h1/review.md verdict pass; set_ .work/h1/review.md reviewed "$($S version h1)"
expect 0 PASS "review đúng HEAD" $S check h1 done
expect 1 "chưa có mốc" "size khi chưa qua cổng build" $S size h1
$S check h1 build >/dev/null; expect 0 "chưa đổi gì" "size lúc mới bắt đầu" $S size h1
echo moi >> src/a.txt; expect 0 "1 insertion" "size thấy thay đổi chưa commit" $S size h1; git checkout -q src/a.txt
echo '{}' > feature_list.json; expect 0 PASS "ghi feature_list sau review, chưa commit" $S check h1 done
git add -A; git commit -qm list; expect 0 PASS "commit feature_list sau review" $S check h1 done
echo y >> src/a.txt; expect 1 "đọc phần này: src/a.txt" "sửa code sau review, nêu tên file chưa commit" $S check h1 done
git commit -qam sau; expect 1 "reviewed" "commit code mới sau review" $S check h1 done
set_ .work/h1/review.md reviewed HEAD; expect 1 "reviewed là 'HEAD'" "reviewed ghi HEAD" $S check h1 done
set_ .work/h1/review.md verdict revise; set_ .work/h1/review.md reviewed "$(git rev-parse HEAD~1)"
expect 1 "chưa đọc bản" "waive bản chưa ai đọc" $S waive h1 "kệ"
set_ .work/h1/review.md reviewed "$($S version h1)"; $S waive h1 "để nguyên lỗi này" >/dev/null
expect 0 PASS "người dùng chấp nhận finding" $S check h1 done
set_ .work/h1/review.md verdict blocked; expect 1 "verdict" "review lại ra kết quả khác thì waiver hết hiệu lực" $S check h1 done
set_ .work/h1/review.md verdict revise; expect 0 PASS "review.md trả về như cũ" $S check h1 done
echo y2 >> src/a.txt; git commit -qam sau2; expect 1 "verdict" "lời chấp nhận hết hiệu lực khi code đổi" $S check h1 done
git rm -q --cached feature_list.json; rm feature_list.json; git commit -qm bo

echo "--- gọi sai"
expect 2 "" "thiếu tham số" $S check f1
expect 2 "không hợp lệ" "id thoát thư mục" $S new ../x bug
expect 2 "không hợp lệ" "loại lạ" $S new z1 chore
expect 1 "Không thấy" "task không tồn tại" $S check nope build

echo "--- project nằm trong thư mục con; repo chưa có commit"
mkdir -p "$R/mono/app con/scripts"; cp scripts/* "$R/mono/app con/scripts/"; git init -q "$R/mono"; echo '.work/' > "$R/mono/app con/.gitignore"
expect 0 "" "new trong thư mục con" bash "$R/mono/app con/scripts/task.sh" new a feature
expect 0 "" ".work nằm cạnh scripts/" test -f "$R/mono/app con/.work/a/task.md"
expect 0 "" "guard save khi chưa có commit" bash "$R/mono/app con/scripts/guard-readonly.sh" save a
expect 0 PASS "guard ở thư mục con, tên có dấu cách" bash "$R/mono/app con/scripts/guard-readonly.sh" verify a
bash "$R/mono/app con/scripts/guard-readonly.sh" save a >/dev/null; echo '#' >> "$R/mono/app con/scripts/task.sh"
expect 1 "task.sh" "guard bắt thay đổi ở thư mục con" bash "$R/mono/app con/scripts/guard-readonly.sh" verify a
M="$R/mono/app con"; mkdir -p "$R/mono/shared" "$M/api"; echo 1 > "$R/mono/shared/x"; echo '.env' >> "$M/.gitignore"
(cd "$R/mono"; git config user.email t@example.invalid; git config user.name t; git config commit.gpgsign false; git add -A; git commit -qm a)
bash "$M/scripts/guard-readonly.sh" save a >/dev/null; echo 2 > "$R/mono/shared/x"
expect 1 "shared/x" "guard bắt thay đổi ngoài thư mục project" bash "$M/scripts/guard-readonly.sh" verify a
(cd "$R/mono"; git checkout -q shared/x)
bash "$M/scripts/guard-readonly.sh" save a >/dev/null; echo k > "$M/api/.env"
expect 1 "api/.env" "guard bắt .env ở thư mục con" bash "$M/scripts/guard-readonly.sh" verify a
bash "$M/scripts/guard-readonly.sh" save a >/dev/null; echo k >> "$M/.work/a/plan.md"
expect 1 "plan.md" "guard bắt .work ở thư mục con" bash "$M/scripts/guard-readonly.sh" verify a
MS="bash scripts/task.sh"
(cd "$M"; $MS new m refactor high >/dev/null; brief .work/m; report .work/m; set_ .work/m/task.md guard_checks x; set_ .work/m/review.md verdict pass; set_ .work/m/review.md reviewed "$(git rev-parse HEAD)")
expect 0 PASS "project thư mục con: review đúng" bash "$M/scripts/task.sh" check m done
echo 2 > "$R/mono/shared/x"; expect 1 "chưa commit" "sửa ngoài thư mục project sau review" bash "$M/scripts/task.sh" check m done
(cd "$R/mono"; git commit -qam b); expect 1 "reviewed" "commit ngoài thư mục project sau review" bash "$M/scripts/task.sh" check m done
rm -rf "$R/mono"

echo "--- guard"
expect 2 "save" "verify khi chưa save" $G verify f1
g() { $G save f1 >/dev/null; }
g; expect 0 PASS "không đổi gì" $G verify f1
g; echo z >> src/a.txt; expect 1 "src/a.txt" "sửa file tracked" $G verify f1; git checkout -q src/a.txt
g; echo n > "src/có dấu.txt"; expect 1 "có dấu" "tạo file mới tên có dấu cách" $G verify f1; rm "src/có dấu.txt"
g; rm src/a.txt; expect 1 "src/a.txt" "xoá file" $G verify f1; git checkout -q src/a.txt
g; chmod +x src/a.txt; expect 1 "src/a.txt" "đổi quyền chạy" $G verify f1; chmod -x src/a.txt
g; echo k >> .work/f1/plan.md; expect 1 "plan.md" "sửa plan của task" $G verify f1
g; echo k >> .work/b1/repro.md; expect 0 PASS "phiên khác sửa task khác" $G verify f1
g; $G save b1 >/dev/null; echo z >> src/a.txt; $G save b1 >/dev/null; expect 1 "src/a.txt" "phiên khác save không che thay đổi" $G verify f1; git checkout -q src/a.txt
echo '.env' >> .git/info/exclude; g; echo S=1 > .env; expect 1 ".env" "tạo .env bị gitignore" $G verify f1; rm .env
g; git commit -q --allow-empty -m lén; expect 1 HEAD "tự commit" $G verify f1
g; git checkout -q --detach; expect 1 "nhánh" "rời nhánh" $G verify f1; git checkout -q -
echo d >> src/a.txt; g; echo d2 >> src/a.txt; expect 1 "src/a.txt" "sửa thêm file vốn đang dở" $G verify f1; git checkout -q src/a.txt
mkdir big; for i in $(seq 3000); do echo $i > big/$i; done; t=$SECONDS; g; t=$((SECONDS-t)); rm -rf big
expect 0 "" "guard 3000 file trong 10 giây (mất ${t}s)" test $t -le 10

echo "--- check-harness"
C="bash $K/scripts/check-harness.sh"
expect 1 "placeholder" "còn {{…}}" $C
for f in docs/WORKFLOW.md .claude/agents/implementer.md; do sed -i.b 's/{{[^}]*}}/đã điền/g' "$f"; rm -f "$f.b"; done
expect 0 PASS "harness đủ" $C
sed -i.b 's/^tools:.*/tools: Read, Bash, Write/' .claude/agents/reviewer.md; rm -f .claude/agents/reviewer.md.b
expect 1 "reviewer.md" "reviewer có Write" $C
cp "$T/agents/reviewer.md" .claude/agents/; sed -i.b '/^effort:/d' .claude/agents/planner.md; rm -f .claude/agents/planner.md.b
expect 1 "planner.md" "thiếu effort" $C

cp "$T/agents/planner.md" .claude/agents/
echo 'token: ${{ secrets.X }}' > docs/ci.md; echo 'echo cu' > scripts/cu.sh
printf '{"features":[{"id":"a","status":"pass","evidence":"npm test: 0","testedAt":"2026-01-01"}]}' > feature_list.json
expect 1 "in-use" "feature pass trong harness mới" $C
expect 0 PASS "harness đang dùng, có CI và script cũ" $C --in-use
printf '{"features":[{"id":"a","status":"pass","evidence":"","testedAt":""}]}' > feature_list.json
expect 1 "evidence" "pass không có bằng chứng" $C --in-use

echo "---"; [ $F -eq 0 ] && echo "PASS: $N ca" || { echo "FAIL: $F/$N ca"; exit 1; }
