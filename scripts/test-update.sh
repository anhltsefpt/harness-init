#!/usr/bin/env bash
# Kiểm scripts/update.py bằng bản sao của skill và một project tạm. Exit 0 = qua hết.
set -uo pipefail
K="$(cd "$(dirname "$0")/.." && pwd)"
R=$(mktemp -d); trap 'rm -rf "$R"' EXIT
N=0; F=0
expect() { # $1=exit mong đợi $2=chuỗi phải có ('' = bỏ qua) $3=tên ca; còn lại=lệnh
  local want=$1 text=$2 name=$3 out rc; shift 3; N=$((N+1)); out=$("$@" 2>&1); rc=$?
  if [ $rc -eq "$want" ] && { [ -z "$text" ] || printf '%s' "$out" | grep -qF -- "$text"; }; then echo "✅ $name (exit $rc)"
  else F=$((F+1)); echo "❌ $name: exit $rc, cần $want${text:+, cần chuỗi '$text'}"; printf '%s\n' "$out" | sed 's/^/     /'; fi
}
conf() { git config user.email t@example.invalid; git config user.name t; git config commit.gpgsign false; }
save() { git add -A; git commit -qm "$1"; }
sub() { sed -i.b "$1" "$2"; rm -f "$2.b"; }

S="$R/skill"; P="$R/project"; mkdir -p "$S" "$P"
cp -R "$K/templates" "$K/scripts" "$K/playbook.html" "$S/"
U="python3 $S/scripts/update.py"
cd "$S" || exit 2; git init -q .; conf; save "bản 1"; V1=$(git rev-parse HEAD)
cd "$P" || exit 2; git init -q .; conf
mkdir -p docs scripts .claude/agents
cp "$S"/templates/m5/docs/* docs/; cp "$S"/templates/m[25]/scripts/* scripts/; cp "$S"/templates/m5/agents/* .claude/agents/
cp "$S/templates/m2/session-handoff.md" .
for f in docs/WORKFLOW.md .claude/agents/implementer.md; do sub 's/{{[^}]*}}/đã điền/g' "$f"; done
{ echo "# Luật riêng"; cat "$S"/templates/m2/AGENTS-snippet.md; echo; cat "$S"/templates/m5/AGENTS-snippet.md; echo "Dòng cuối của repo"; } > AGENTS.md
save init

echo "--- mốc phiên bản"
expect 2 "Đưa bản harness" "không có lệnh" $U
expect 2 "chưa có .harness-version" "check khi chưa stamp" $U check
expect 2 "không có commit" "stamp commit lạ" $U stamp khong-co
expect 0 "" "stamp" $U stamp
expect 0 "$V1" "mốc là commit của skill" cat .harness-version
save stamp
expect 0 "bản mới nhất" "chưa có gì mới" $U check
echo "x" >> "$S/templates/m5/docs/WORKFLOW.md"
expect 2 "chưa commit" "skill có sửa đổi chưa commit" $U check
git -C "$S" checkout -q -- .
expect 2 "gốc git của project" "chạy trong thư mục con" bash -c "cd docs && $U check"
expect 2 "chính repo harness-init" "chạy trong skill" bash -c "cd '$S' && $U check"

echo "--- trộn tự động"
cd "$S"; echo "Luật mới cuối file" >> templates/m5/docs/WORKFLOW.md
echo "# script mới" > templates/m5/scripts/moi.sh; chmod +x templates/m5/scripts/moi.sh
echo "Luật M5 mới" >> templates/m5/AGENTS-snippet.md
echo "# chỉ M7" >> templates/m7/scripts/loop.sh
echo "<!-- mới -->" >> playbook.html; save "bản 2"; V2=$(git rev-parse HEAD); cd "$P"
expect 0 "Trộn tự động được hết" "check báo trộn được" $U check
expect 0 "playbook.html có đổi" "check báo playbook đổi" $U check
expect 0 "" "check không sửa file" git diff --exit-code
sub '1s/$/ dở dang/' docs/WORKFLOW.md
expect 1 "chưa commit: docs/WORKFLOW.md" "apply khi file chưa commit" $U apply
expect 1 "" "apply bị chặn thì chưa ghi gì" test -e scripts/moi.sh
git checkout -q -- docs/WORKFLOW.md
expect 0 "" "apply" $U apply
expect 0 "" "có luật mới" grep -q "Luật mới cuối file" docs/WORKFLOW.md
expect 0 "" "giữ chỗ đã điền" grep -q "đã điền" docs/WORKFLOW.md
expect 0 "" "file mới có quyền chạy" test -x scripts/moi.sh
expect 0 "" "AGENTS.md có luật mới" grep -q "Luật M5 mới" AGENTS.md
expect 0 "" "AGENTS.md giữ luật riêng" grep -q "Luật riêng" AGENTS.md
expect 0 "" "AGENTS.md giữ dòng cuối" grep -q "Dòng cuối của repo" AGENTS.md
expect 1 "" "không thêm module chưa dùng" test -e scripts/loop.sh
expect 0 "$V2" "mốc tăng" cat .harness-version
save up; expect 0 "bản mới nhất" "chạy lại không còn gì" $U apply

echo "--- xung đột"
sub 's/^Lệnh kiểm: .*/Lệnh kiểm: npm test/' .claude/agents/implementer.md
sub 's/^Luật M5 mới$/Luật M5 tự sửa/' AGENTS.md; rm scripts/moi.sh; save "tùy biến"
cd "$S"; sub 's/^Lệnh kiểm: .*/Lệnh kiểm bắt buộc: `{{LỆNH}}`/' templates/m5/agents/implementer.md
echo "Luật M5 bản 3" >> templates/m5/AGENTS-snippet.md; echo "# đổi" >> templates/m5/scripts/moi.sh
echo "Thêm dòng" >> templates/m5/docs/WORKFLOW.md; save "bản 3"; V3=$(git rev-parse HEAD); cd "$P"
expect 1 "2 mục phải trộn tay" "check báo xung đột" $U check
expect 1 "Lệnh kiểm bắt buộc" "apply in phần phải trộn tay" $U apply
expect 0 "" "file xung đột giữ nguyên" grep -qx "Lệnh kiểm: npm test" .claude/agents/implementer.md
expect 1 "" "không để lại dấu xung đột" grep -rq '<<<<<<<' .claude docs scripts AGENTS.md
expect 0 "" "file không xung đột vẫn được cập nhật" grep -q "Thêm dòng" docs/WORKFLOW.md
expect 1 "" "không khôi phục file repo đã xoá" test -e scripts/moi.sh
expect 0 "$V2" "còn xung đột thì mốc chưa tăng" cat .harness-version
expect 0 "" "trộn tay xong thì stamp" $U stamp; save up3
expect 0 "bản mới nhất" "sau khi stamp" $U check

echo "--- file trùng tên, skill cũ hơn, placeholder mới"
echo "của repo" > docs/THEM.md; save them
cd "$S"; echo "của harness" > templates/m5/docs/THEM.md; echo 'Điền {{MỚI}}' >> templates/m2/scripts/check-handoff.sh; save "bản 4"; cd "$P"
expect 1 "repo đã có file cùng tên" "không đè file cùng tên" $U apply
expect 0 "của repo" "file của repo còn nguyên" cat docs/THEM.md
git checkout -q -- .; expect 1 "cần điền" "báo placeholder mới" $U check
git -C "$S" checkout -q "$V1"; expect 2 "git pull" "skill cũ hơn project" $U check
echo "---"; [ $F -eq 0 ] && echo "PASS: $N ca" || { echo "FAIL: $F/$N ca"; exit 1; }
