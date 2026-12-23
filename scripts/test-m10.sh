#!/usr/bin/env bash
# Kiểm templates/m10 trong repo tạm. Exit 0 = qua hết. Không cần simulator: bằng chứng của M8 được ghi giả.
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
set_() { awk -v k="$2:" -v v="$3" 'index($0,k)==1 {print k " " v; next} {print}' "$1" > "$1.t" && mv "$1.t" "$1"; }

cd "$P" || exit 2; git init -q .; git config user.email t@example.invalid; git config user.name t; git config commit.gpgsign false
mkdir -p docs scripts/gates e2e src/app src/components design
cp "$T"/m5/docs/* "$T"/m8/docs/MOBILE.md "$T"/m10/docs/DESIGN.md docs/; cp "$T"/m5/scripts/* "$T"/m8/scripts/mobile.mjs "$T"/m10/scripts/design.mjs scripts/; cp -R "$T"/m10/scripts/gates/. scripts/gates/
echo '.work/' > .gitignore; echo '{"events":{}}' > docs/events.json; echo x > e2e/smoke.yaml; echo '<p>A</p>' > design/a.html
echo '{"bundleId":"x.y","devices":{"main":"A","small":"B"},"build":"true","app":["src"],"ui":["src/app","src/components"],"money":["src/pay"],"smoke":"e2e/smoke.yaml","events":"docs/events.json"}' > mobile.config.json
conf() { echo '{"theme":"src/theme.ts","screens":["src/app"],"critical":["src/app/home.tsx"],"iconPackage":"phosphor-react-native","allow":['"${1:-}"']}' > design.config.json; }
conf
cat > src/theme.ts <<'X'
export const colors = { ink: "#111111" };
export const radius = { small: 6, card: 12 };
export const space = { s: 8, m: 16 };
export const type = { title: { fontSize: 30, fontFamily: "Serif" }, body: { fontSize: 16 }, note: { fontSize: 13 } };
X
cat > src/app/home.tsx <<'X'
import { Basket } from "phosphor-react-native";
import { colors, radius, space, type } from "../theme";
// fontSize: 99, "#ff0000" trong comment thì bỏ qua
/* 🎉 rgba(0,0,0,1) */
export default () => <Text style={[type.title, { color: colors.ink, padding: space.m, margin: -8, gap: 0, borderRadius: radius.card, backgroundColor: "transparent" }]}>See https://example.com/#abc123 now ©</Text>;
X
git add -A; git commit -qm init
D="node scripts/design.mjs" S="bash scripts/task.sh" H=src/app/home.tsx
bad() { cp $H "$P/.git/keep"; printf '%s\n' "$3" >> $H; expect 1 "$1" "$2" $D lint; cp "$P/.git/keep" $H; }
theme() { cp src/theme.ts "$P/.git/keep"; sed -i.b "$3" src/theme.ts; rm src/theme.ts.b; expect 1 "$1" "$2" $D lint; cp "$P/.git/keep" src/theme.ts; }

echo "--- lint"
expect 2 "design.mjs lint" "gọi sai" $D
expect 0 "đúng quy chuẩn" "file sạch" $D lint
bad "$H:6: [color]" "mã màu, đúng số dòng" 'const a = { color: "#ff0000" };'
bad "[color]" "mã màu 3 số" "const a = '#fff';"
bad "[color]" "rgba" 'const a = "rgba(0,0,0,.5)";'
bad "màu 'white'" "tên màu trong style" 'const a = { backgroundColor: "white" };'
bad "màu 'red'" "tên màu trong prop" 'const a = <Icon color="red" />;'
bad "fontSize ghi thẳng" "cỡ chữ" 'const a = { fontSize: 15 };'
bad "fontWeight ghi thẳng" "in đậm tuỳ tiện" 'const a = { fontWeight: "700" };'
bad "fontFamily ghi thẳng" "font" 'const a = { fontFamily: "Inter" };'
bad "borderRadius: 999" "bo góc" 'const a = { borderRadius: 999 };'
bad "borderTopLeftRadius: 7" "bo một góc" 'const a = { borderTopLeftRadius: 7 };'
bad "paddingTop: 13" "khoảng cách lạ" 'const a = { paddingTop: 13 };'
bad "'lucide-react-native'" "icon bộ khác" 'import { X } from "lucide-react-native";'
bad "'@expo/vector-icons/Feather'" "icon bộ khác, import thẳng" 'import Feather from "@expo/vector-icons/Feather";'
bad "sáo mòn 'Sparkle'" "icon lấp lánh" 'import { Sparkle } from "phosphor-react-native";'
bad "sáo mòn 'RocketLaunch'" "icon sáo mòn, nhiều dòng" $'import {\n  House,\n  RocketLaunch,\n} from "phosphor-react-native";'
bad "[emoji]" "emoji" 'const a = "Done 🎉";'
bad "[gradient]" "chuyển màu" 'import { LinearGradient } from "expo-linear-gradient";'
bad "<Button> bấm không ra gì" "nút không làm gì" $'const a = <Button\n  label="Buy" style={({ pressed }) => [pressed && 1]} />;'
sed -i.b 's/$/ /' $H; printf 'const b = <Pressable style={({ p }) => [p]} onPress={() => go()} />; const c = <Pressable {...rest} />;\n' >> $H; expect 0 "" "nút có việc để làm" $D lint; mv $H.b $H
mkdir -p src/lib; echo 'export const c = "#abcdef";' > src/lib/c.ts; expect 1 "src/lib/c.ts:1: [color]" "giấu màu ở file ngoài thư mục UI" $D lint; rm src/lib/c.ts
echo 'const a = "#ffffff";' > src/app/home.test.tsx; expect 0 "" "bỏ qua test" $D lint; rm src/app/home.test.tsx
theme "cỡ chữ 11 nhỏ hơn 13" "theme có chữ quá nhỏ" 's/fontSize: 13/fontSize: 11/'
theme "kiểu bo góc, tối đa 4" "theme quá nhiều bo góc" 's/small: 6/a: 1, b: 2, c: 3, small: 6/'
theme "9 cỡ chữ, tối đa 8" "theme quá nhiều cỡ chữ" 's/note:/a: { fontSize: 17 }, b: { fontSize: 18 }, c: { fontSize: 19 }, d: { fontSize: 20 }, e: { fontSize: 21 }, f: { fontSize: 22 }, note:/'
theme "thiếu 'export const space" "theme thiếu space" 's/const space/const spc/'
cp $H .git/k2; echo 'const a = "rgba(0,0,0,.5)";' >> $H; conf '{"file":"src/app/home.tsx","rule":"color","why":"lớp tối trên ảnh"}'; expect 0 "" "ngoại lệ đã ghi lý do" $D lint
echo 'const b = { fontSize: 9 };' >> $H; expect 1 "[type]" "ngoại lệ chỉ cho đúng một luật" $D lint; cp .git/k2 $H
conf '{"file":"src/app/home.tsx","rule":"color","why":""}'; expect 2 "mục 'allow' sai" "ngoại lệ không lý do" $D lint
cp "$T/m10/design.config.json" .; expect 2 "chưa điền" "cấu hình chưa điền" $D lint; conf
git add -A; git commit -qm base

echo "--- cổng"
small() { $S new "$1" small >/dev/null; put ".work/$1/task.md" "Lời người dùng" x; set_ ".work/$1/task.md" skip_plan_because x; set_ ".work/$1/task.md" verified x; }
big() { $S new "$1" refactor >/dev/null; for h in "Lời người dùng" "Xong khi" "Pre-flight"; do put ".work/$1/task.md" "$h" x; done; set_ ".work/$1/task.md" guard_checks x
  for h in "Kiểm chứng" "Đã tự quyết" "Chưa làm"; do put ".work/$1/report.md" "$h" x; done; $S check "$1" build >/dev/null; }
# Giả ảnh mà mobile.mjs shot ghi ra cho code hiện tại.
shoot() { mkdir -p ".work/$1/mobile"; cat > .work/shoot.mjs <<X
import { config, appHash, save, sha } from "../scripts/mobile.mjs"; import fs from "node:fs"; config();
const shots = ["main","small"].map((d) => { const file = ".work/$1/mobile/home-"+d+".png"; fs.writeFileSync(file, d + appHash()); return { name: "home", device: d, file, sha: sha(fs.readFileSync(file)), hash: appHash() }; });
save(".work/$1/mobile/evidence.json", { runs: [], shots });
X
  node .work/shoot.mjs; }
answer() { for d in main small; do printf '### home-%s.png\n- Để làm gì: xem món tối nay\n- Bấm gì tiếp: Open grocery list\n- Khó hiểu: %s\n' "$d" "$2"; done > ".work/$1/look.md"; }
small s0; echo x > docs/x.md; expect 0 "không đổi giao diện" "chỉ đổi docs" $D gate s0
small s1; echo '// a' >> $H; expect 0 PASS "small sửa màn có sẵn" $S check s1 done
echo 'const a = { fontSize: 15 };' >> $H; expect 1 "chỗ sai quy chuẩn" "small nhưng lệch quy chuẩn" $S check s1 done; git checkout -q $H
sed -i.b 's/fontSize: 16/fontSize: 12/' src/theme.ts; rm src/theme.ts.b; expect 1 "nhỏ hơn 13" "chỉ sửa theme cũng bị kiểm" $S check s1 done; git checkout -q src/theme.ts
echo 'export default 1;' > src/app/new.tsx; expect 1 "không phải việc small" "màn mới gắn nhãn small" $S check s1 done; rm src/app/new.tsx
big b1; echo '// b' >> $H
expect 1 "chưa có phương án" "việc lớn chưa ai chọn" $S check b1 done
expect 2 "thiếu lời" "same không lý do" $D same b1 " "
expect 0 "Đã ghi" "same" $D same b1 "chỉ tách component"
expect 0 PASS "bố cục giữ nguyên" $S check b1 done
echo 'export default 1;' > src/app/new.tsx; expect 1 "chưa có phương án" "same không che được màn mới" $S check b1 done
expect 2 "không thấy bản vẽ" "pick file không có" $D pick b1 design/khong.html "chọn A"
expect 0 "Đã ghi" "pick" $D pick b1 design/a.html "chọn A"
expect 1 "first-look chưa xem" "chưa có người xem lần đầu" $S check b1 done
expect 1 "chưa có ảnh" "look khi chưa chụp" $D look b1
shoot b1; expect 1 "chưa có câu trả lời cho home-main.png" "look khi chưa có câu trả lời" $D look b1
answer b1 ""; expect 1 "thiếu 'Khó hiểu'" "câu trả lời thiếu mục" $D look b1
answer b1 "không"; expect 0 "Đã ghi" "look" $D look b1
expect 1 "người dùng chưa đồng ý" "màn quan trọng chưa được xem" $S check b1 done
expect 0 "Đã ghi" "accept" $D accept b1 "ok đẹp"
expect 0 PASS "đủ hết" $S check b1 done
echo sửa >> .work/b1/look.md; expect 1 "first-look chưa xem" "sửa câu trả lời sau khi ghi" $S check b1 done; answer b1 "không"
echo '<p>B</p>' > design/a.html; expect 1 "đã đổi hoặc mất" "bản vẽ đổi sau khi chọn" $S check b1 done; git checkout -q design/a.html
echo '// c' >> $H; expect 1 "người dùng chưa đồng ý" "sửa code sau khi được đồng ý" $S check b1 done
expect 1 "chưa có ảnh" "accept bằng ảnh cũ" $D accept b1 "ok"

echo "--- storyboard"
feat() { $S new "$1" feature >/dev/null; for h in "Lời người dùng" "Xong khi" "Pre-flight"; do put ".work/$1/task.md" "$h" x; done; echo plan > ".work/$1/plan.md"; $S approve "$1" "làm đi" >/dev/null
  for h in "Kiểm chứng" "Đã tự quyết" "Chưa làm"; do put ".work/$1/report.md" "$h" x; done; }
board() { printf '%s\n' "$@" > design/board.html; }
OK1='<figure data-frame="home" data-to="play">' OK2='<figure class="x" data-to="result home" data-frame="play">' OK3="<figure data-frame='result' data-end>"
git checkout -q . ; feat f1
expect 1 "chưa có storyboard" "tính năng chưa có storyboard thì chưa được code" $S check f1 build
[ ! -f .work/f1/base.md ]; expect 0 "" "bị chặn thì chưa ghi mốc bắt đầu" test $? -eq 0
board "$OK1" "$OK2" "$OK3"
expect 2 "không thấy storyboard" "board file không có" $D board f1 design/khong.html "ok"
expect 2 "thiếu lời" "board không có lời người dùng" $D board f1 design/board.html " "
board '<p>chỉ có chữ</p>'; expect 1 "chưa có khung nào" "storyboard không có khung" $D board f1 design/board.html "ok"
board "$OK1" "$OK2"; expect 1 "'play' dẫn tới 'result' nhưng không có khung này" "nút dẫn tới khung không có" $D board f1 design/board.html "ok"
board "$OK1" "$OK2" '<figure data-frame="result">'; expect 1 "'result' không dẫn tới đâu" "khung cụt đường" $D board f1 design/board.html "ok"
board "$OK1" "$OK2" "$OK3" '<figure data-frame="paywall" data-end>'; expect 1 "không khung nào dẫn tới 'paywall'" "khung mồ côi" $D board f1 design/board.html "ok"
board "$OK1" "$OK2" "$OK3" '<figure data-frame="play" data-end>'; expect 1 "trùng tên" "hai khung trùng tên" $D board f1 design/board.html "ok"
board "<!-- $OK1 -->" "$OK2"; expect 1 "không có khung này" "khung trong comment không tính" $D board f1 design/board.html "ok"
board "$OK1" "$OK2" "$OK3"; expect 0 "3 khung" "storyboard đủ" $D board f1 design/board.html "ok, vẽ đúng rồi"
expect 0 PASS "có storyboard thì được code" $S check f1 build
echo '<!-- thêm -->' >> design/board.html; expect 1 "đã đổi hoặc mất" "storyboard đổi sau khi duyệt" $S check f1 build
echo '// d' >> $H; $D pick f1 design/a.html "chọn A" >/dev/null; shoot f1; answer f1 "không"; $D look f1 >/dev/null; $D accept f1 "ok" >/dev/null
expect 1 "storyboard design/board.html đã đổi" "lúc báo xong vẫn kiểm storyboard" $S check f1 done
$D board f1 design/board.html "ok bản mới" >/dev/null; expect 0 PASS "duyệt lại thì xong" $S check f1 done
feat f2; expect 2 "thiếu lời" "bỏ storyboard không lý do" $D noboard f2 " "
expect 0 "Đã ghi" "bỏ storyboard có lý do" $D noboard f2 "chỉ thêm một dòng ở trang chính"
expect 0 PASS "không cần storyboard" $S check f2 build
echo 'export default 1;' > src/app/new.tsx; expect 1 "màn mới (src/app/new.tsx) nhưng không có storyboard" "noboard không che được màn mới" $D gate f2; rm src/app/new.tsx
big b2; expect 0 PASS "refactor không cần storyboard" $S check b2 build
git checkout -q .

echo "--- check-harness"
cp -R "$T"/m8/scripts/gates/. scripts/gates/; mkdir -p .claude/agents; cp "$T"/m5/agents/* "$T"/m10/agents/* .claude/agents/; sed -i.b 's/{{[^}]*}}/x/g' .claude/agents/*.md docs/*.md; rm -f .claude/agents/*.b docs/*.b
{ cat "$T/m5/AGENTS-snippet.md"; echo; cat "$T/m8/AGENTS-snippet.md"; echo; cat "$T/m10/AGENTS-snippet.md"; } > AGENTS.md
C="bash $K/scripts/check-harness.sh"
expect 0 PASS "harness có M5, M8, M10" $C
mv .claude/agents/first-look.md k; expect 1 "first-look.md" "thiếu agent" $C; mv k .claude/agents/first-look.md
sed -i.b 's/^tools: Read$/tools: Read, Bash/' .claude/agents/first-look.md; expect 1 "chỉ được có Read" "first-look đọc được code" $C; mv .claude/agents/first-look.md.b .claude/agents/first-look.md
mv scripts/gates/design.sh k; expect 1 "thiếu scripts/gates/design.sh" "thiếu cổng" $C; mv k scripts/gates/design.sh
mv scripts/gates/build/storyboard.sh k; expect 1 "thiếu scripts/gates/build/storyboard.sh" "thiếu cổng storyboard" $C; mv k scripts/gates/build/storyboard.sh
cp "$T/m10/docs/DESIGN.md" docs/; expect 1 "DESIGN.md" "DESIGN.md chưa điền" $C
echo "---"; [ $F -eq 0 ] && echo "PASS: $N ca" || { echo "FAIL: $F/$N ca"; exit 1; }
