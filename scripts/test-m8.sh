#!/usr/bin/env bash
# Kiểm templates/m8 trong repo tạm, với xcrun, maestro và npx giả. Exit 0 = qua hết.
# Không thay cho lần chạy trên app thật: phần simulator thật phải thử bằng một app.
set -uo pipefail
K="$(cd "$(dirname "$0")/.." && pwd)"; T="$K/templates"
R=$(cd "$(mktemp -d)" && pwd -P); P="$R/app"; mkdir -p "$P" "$R/bin" "$R/tmp"
trap 'cd "$P" && node scripts/mobile.mjs stop >/dev/null 2>&1; cd /; rm -rf "$R"' EXIT
export TMPDIR="$R/tmp" FAKE="$R" PATH="$R/bin:$PATH"
N=0; F=0
expect() { # $1=exit mong đợi $2=chuỗi phải có ('' = bỏ qua) $3=tên ca; còn lại=lệnh
  local want=$1 text=$2 name=$3 out rc; shift 3; N=$((N+1)); out=$("$@" 2>&1); rc=$?
  if [ $rc -eq "$want" ] && { [ -z "$text" ] || printf '%s' "$out" | grep -qF -- "$text"; }; then echo "✅ $name (exit $rc)"
  else F=$((F+1)); echo "❌ $name: exit $rc, cần $want${text:+, cần chuỗi '$text'}"; printf '%s\n' "$out" | sed 's/^/     /'; fi
}
put() { awk -v h="## $2" -v v="$3" '{print} $0==h {print v}' "$1" > "$1.t" && mv "$1.t" "$1"; }
set_() { awk -v k="$2:" -v v="$3" 'index($0,k)==1 {print k " " v; next} {print}' "$1" > "$1.t" && mv "$1.t" "$1"; }

cat > "$R/bin/xcrun" <<'X'
#!/usr/bin/env bash
case "$2" in
  list) echo '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-18-4":[{"name":"Big","udid":"U1","state":"Booted"}],"com.apple.CoreSimulator.SimRuntime.iOS-17-5":[{"name":"SE","udid":"U2","state":"Booted"}]}}';;
  get_app_container) [ -d "$FAKE/installed/X.app" ] && echo "$FAKE/installed/X.app" || exit 1;;
  io) echo "png $3 $(cat "$FAKE/screen" 2>/dev/null)" > "$5";;
esac
X
cat > "$R/bin/maestro" <<'X'
#!/usr/bin/env bash
[ -f "$FAKE/log" ] && cat "$FAKE/log" >> .work/mobile/metro.log
[ -f "$FAKE/edit" ] && { echo "// đổi" >> src/app/home.tsx; }
[ ! -f "$FAKE/red" ] || { echo 'Assertion is false: "Home" is visible'; exit 1; }
X
cat > "$R/bin/npx" <<'X'
#!/usr/bin/env bash
case "$1 $2" in
  "fingerprint "*) echo "{\"hash\":\"$(cat app.json | shasum | cut -c1-20)\"}";;
  "expo start") exec node -e 'require("http").createServer((q,s)=>{s.setHeader("X-React-Native-Project-Root",process.cwd());s.end("packager-status:running")}).listen(+process.argv[1])' "$4";;
  "expo install") [ ! -f "$FAKE/skew" ] || { cat "$FAKE/skew"; exit 1; };;
esac
X
chmod +x "$R"/bin/*
cd "$P" || exit 2; git init -q .; git config user.email t@example.invalid; git config user.name t; git config commit.gpgsign false
mkdir -p docs scripts/gates e2e src/app src/paywall
cp "$T"/m5/docs/* "$T/m8/docs/MOBILE.md" docs/; cp "$T"/m5/scripts/* scripts/; cp "$T/m8/scripts/mobile.mjs" scripts/; cp "$T"/m8/scripts/gates/* scripts/gates/
echo '{}' > app.json; echo 'a' > src/app/home.tsx; echo 'l' > src/logic.ts; echo 'p' > src/paywall/buy.ts; echo '.work/' > .gitignore
for f in smoke detail success cancel error restore expired; do echo "appId: x # $f" > e2e/$f.yaml; done
PORT=$((20000 + RANDOM % 20000))
cat > mobile.config.json <<J
{"bundleId":"x.y","devices":{"main":"Big","small":"SE"},"port":$PORT,"build":"[ ! -f \$FAKE/badbuild ] && mkdir -p \$FAKE/installed/X.app","app":["src","app.json"],"ui":["src/app"],"money":["src/paywall"],"smoke":"e2e/smoke.yaml","purchaseFlows":{"success":"e2e/success.yaml","cancel":"e2e/cancel.yaml","error":"e2e/error.yaml","restore":"e2e/restore.yaml","expired":"e2e/expired.yaml"},"events":"docs/events.json","ignoreErrors":["known issue"]}
J
echo '{"events":{"buy":{"props":["plan"],"funnel":true}},"flows":{"e2e/success.yaml":{"buy":1}}}' > docs/events.json
git add -A; git commit -qm init
M="node scripts/mobile.mjs" S="bash scripts/task.sh"
small() { $S new "$1" small >/dev/null; put ".work/$1/task.md" "Lời người dùng" x; set_ ".work/$1/task.md" skip_plan_because "một chỗ"; set_ ".work/$1/task.md" verified "đã xem"; }
note() { sed -i.b 's/|  |$/| không lỗi |/' ".work/$1/mobile/shots.md"; }

echo "--- cấu hình và build"
expect 2 "mobile.mjs doctor" "gọi sai" $M
expect 0 "ổn" "doctor" $M doctor
echo "  expo-camera@57.0.1 - expected version: ~58.0.2" > "$R/skew"; expect 1 "lệch SDK" "package lệch SDK" $M doctor
echo "  react-native@0.86.1 - expected version: 0.88.0" > "$R/skew"; expect 1 "lệch SDK" "react-native lệch bản 0.x" $M doctor
echo "  expo-camera@58.0.1 - expected version: ~58.0.2" > "$R/skew"; expect 0 "không bắt buộc" "chỉ lệch bản vá" $M doctor
echo "network down" > "$R/skew"; expect 1 "check hỏng" "không kiểm được package" $M doctor; rm "$R/skew"
sed -i.b 's/"buy":1/"buy":0/' docs/events.json; expect 1 "event phễu 'buy'" "event phễu chưa có flow kiểm" $M doctor; mv docs/events.json.b docs/events.json
cp mobile.config.json c; sed -i.b 's/"cancel":"[^"]*",//' mobile.config.json; expect 1 "chưa có purchaseFlows.cancel" "có file tiền mà thiếu flow mua" $M doctor
sed -i.b 's/"money":\["src\/paywall"\]/"money":[]/' mobile.config.json; expect 0 "ổn" "app chưa bán gì thì không cần flow mua" $M doctor; mv c mobile.config.json; rm -f *.b
mv mobile.config.json c; expect 2 "thiếu mobile.config.json" "thiếu cấu hình" $M doctor; mv c mobile.config.json
small d1; expect 0 PASS "không đổi app thì không cần bằng chứng" $S check d1 done
echo doc >> docs/MOBILE.md; expect 0 PASS "chỉ đổi docs" $S check d1 done
mkdir -p src/__tests__; echo t > src/__tests__/a.test.ts; expect 0 PASS "chỉ đổi test" $S check d1 done
expect 1 "chưa có dev build" "smoke khi chưa build" $M smoke d1
touch "$R/badbuild"; expect 1 "build hỏng" "build hỏng" $M build; rm "$R/badbuild"
expect 0 "Đã build" "build" $M build
expect 0 "dùng lại" "build lại khi native không đổi" $M build
git add -A; git commit -qm base

echo "--- smoke"
small l1; echo x >> src/logic.ts
expect 1 "smoke chưa chạy" "đổi logic mà chưa smoke" $S check l1 done
expect 0 "Xanh" "smoke" $M smoke l1
expect 0 PASS "đổi logic, đã smoke" $S check l1 done
echo x >> src/logic.ts; expect 1 "đã cũ" "sửa code sau khi smoke" $S check l1 done
touch "$R/red"; expect 1 "flow đỏ" "flow đỏ" $M smoke l1; expect 1 "smoke đỏ" "cổng khi smoke đỏ" $S check l1 done; rm "$R/red"
echo ' ERROR  TypeError: x is undefined' > "$R/log"; expect 1 "lỗi JS" "flow xanh nhưng app in lỗi" $M smoke l1
echo ' ERROR  known issue' > "$R/log"; expect 0 "Xanh" "lỗi đã cho bỏ qua" $M smoke l1; rm "$R/log"
touch "$R/edit"; expect 1 "đổi trong lúc chạy" "code đổi giữa chừng" $M smoke l1; rm "$R/edit"
git add -A; git commit -qm l1

echo "--- UI"
small u1; echo x >> src/app/home.tsx; $M smoke u1 >/dev/null
expect 1 "chưa có ảnh" "đổi UI mà chưa chụp" $S check u1 done
expect 0 "Mở từng ảnh" "chụp hai máy" $M shot u1 home e2e/detail.yaml
expect 1 "chưa ghi thấy gì" "chưa xem ảnh" $S check u1 done
note u1; expect 0 PASS "small có ảnh, đã xem" $S check u1 done
echo giả > .work/u1/mobile/home-small.png; expect 1 "chưa có ảnh" "ảnh bị thay" $S check u1 done
$M shot u1 home e2e/detail.yaml >/dev/null; expect 1 "chưa ghi thấy gì" "chụp lại thì phải xem lại" $S check u1 done
git add -A; git commit -qm u1
$S new f1 refactor >/dev/null; for h in "Lời người dùng" "Xong khi" "Pre-flight"; do put .work/f1/task.md "$h" x; done; set_ .work/f1/task.md guard_checks x
for h in "Kiểm chứng" "Đã tự quyết" "Chưa làm"; do put .work/f1/report.md "$h" x; done
$S check f1 build >/dev/null; echo y >> src/app/home.tsx; $M smoke f1 >/dev/null; mkdir -p .work/f1; cp e2e/detail.yaml .work/f1/go.yaml
$M shot f1 home .work/f1/go.yaml >/dev/null; note f1
expect 1 "chưa có flow nào" "việc lớn chỉ có flow tạm" $S check f1 done
expect 0 "" "chạy flow trong e2e" $M run f1 e2e/detail.yaml
expect 0 PASS "việc lớn đủ bằng chứng" $S check f1 done
echo "# sửa" >> e2e/detail.yaml; expect 1 "chưa có flow nào" "flow đổi sau khi chạy" $S check f1 done
git add -A; git commit -qm f1

echo "--- tiền và event"
small m1; echo x >> src/paywall/buy.ts; $M smoke m1 >/dev/null
expect 1 "risk là 'normal'" "đụng tiền mà risk normal" $S check m1 done
expect 1 "tình huống mua 'restore' chưa chạy" "thiếu flow mua" $S check m1 done
set_ .work/m1/task.md risk high
expect 1 "bắn 0 lần" "event không bắn" $M run m1 e2e/success.yaml
printf ' LOG  [event] {"name":"buy","props":{"plan":"y"}}\n%.0s' 1 2 > "$R/log"; expect 1 "bắn trùng" "event bắn trùng" $M run m1 e2e/success.yaml
echo ' LOG  [event] {"name":"buy","props":{}}' > "$R/log"; expect 1 "thiếu thuộc tính: plan" "event thiếu thuộc tính" $M run m1 e2e/success.yaml
echo ' LOG  [event] {"name":"bui","props":{}}' > "$R/log"; expect 1 "event lạ 'bui'" "event sai tên" $M run m1 e2e/cancel.yaml
echo ' LOG  [event] {"name":"buy","props":{"plan":"y"}}' > "$R/log"
for f in success cancel error restore expired; do $M run m1 e2e/$f.yaml >/dev/null; done; rm "$R/log"
expect 0 "đủ bằng chứng" "đủ 5 tình huống mua" $M gate m1

echo "--- check-harness"
cp -R "$T/m5/agents" .claude-agents; mkdir -p .claude; mv .claude-agents .claude/agents; sed -i.b 's/{{[^}]*}}/x/g' .claude/agents/*.md docs/WORKFLOW.md; rm -f .claude/agents/*.b docs/*.b *.b
{ cat "$T/m5/AGENTS-snippet.md"; echo; cat "$T/m8/AGENTS-snippet.md"; } > AGENTS.md
H="bash $K/scripts/check-harness.sh"
expect 0 PASS "harness có M5, M8" $H
cp e2e/smoke.yaml s; cp "$T/m8/e2e/smoke.yaml" e2e/; expect 1 "Còn placeholder trong file M8" "smoke chưa điền" $H; mv s e2e/smoke.yaml
cp "$T/m8/mobile.config.json" c; mv mobile.config.json c0; mv c mobile.config.json; mv docs/events.json e0; expect 1 "Còn placeholder trong file M8" "chưa điền, lại thiếu một file" $H; mv c0 mobile.config.json; mv e0 docs/events.json
mv scripts/gates g; expect 1 "thiếu scripts/gates/mobile.sh" "thiếu cổng mobile" $H; mv g scripts/gates
cp "$T/m5/AGENTS-snippet.md" AGENTS.md; expect 1 "chưa trỏ tới docs/MOBILE.md" "AGENTS.md thiếu mục Mobile" $H
rm AGENTS.md; rm -r .claude; git checkout -q docs/WORKFLOW.md

echo "--- môi trường"
echo '{"a":1}' > app.json; expect 1 "phần native đã đổi" "native đổi mà chưa build lại" $M smoke m1; git checkout -q app.json
echo $$ > "$TMPDIR/harness-mobile.lock"; expect 1 "đang được tiến trình" "simulator đang bận" $M smoke m1
echo 999999 > "$TMPDIR/harness-mobile.lock"; expect 0 Xanh "khoá của tiến trình đã chết" $M smoke m1
expect 0 "Đã tắt" "stop" $M stop
( cd "$R" && exec npx expo start --port $PORT ) & OTHER=$!; sleep 1
expect 1 "đang có Metro khác" "Metro của repo khác" $M smoke m1; kill $OTHER; wait $OTHER 2>/dev/null
expect 2 "không thấy flow" "flow không có" $M run m1 e2e/khong.yaml
echo "---"; [ $F -eq 0 ] && echo "PASS: $N ca" || { echo "FAIL: $F/$N ca"; exit 1; }
