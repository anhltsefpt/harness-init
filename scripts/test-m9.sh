#!/usr/bin/env bash
# Kiểm templates/m9 trong repo tạm, với simulator giả và App Store Connect giả. Exit 0 = qua hết.
# Không gọi mạng ra ngoài, không đụng tài khoản thật.
set -uo pipefail
K="$(cd "$(dirname "$0")/.." && pwd)"; T="$K/templates"
R=$(cd "$(mktemp -d)" && pwd -P); P="$R/app"; mkdir -p "$P" "$R/bin" "$R/tmp" "$R/rel"
trap 'kill $SRV; wait $SRV 2>/dev/null; cd /; rm -rf "$R"' EXIT
export TMPDIR="$R/tmp" FAKE="$R" PATH="$R/bin:$PATH" HARNESS_RELEASES="$R/rel" HOME="$R"
N=0; F=0
expect() { # $1=exit mong đợi $2=chuỗi phải có ('' = bỏ qua) $3=tên ca; còn lại=lệnh
  local want=$1 text=$2 name=$3 out rc; shift 3; N=$((N+1)); out=$("$@" 2>&1); rc=$?
  if [ $rc -eq "$want" ] && { [ -z "$text" ] || printf '%s' "$out" | grep -qF -- "$text"; }; then echo "✅ $name (exit $rc)"
  else F=$((F+1)); echo "❌ $name: exit $rc, cần $want${text:+, cần chuỗi '$text'}"; printf '%s\n' "$out" | sed 's/^/     /'; fi
}
set_() { awk -v k="$2:" -v v="$3" 'index($0,k)==1 {print k " " v; next} {print}' "$1" > "$1.t" && mv "$1.t" "$1"; }
put() { awk -v h="## $2" -v v="$3" '{print} $0==h {print v}' "$1" > "$1.t" && mv "$1.t" "$1"; }

cat > "$R/bin/xcrun" <<'X'
#!/usr/bin/env bash
D="$FAKE/dev-$3"
case "$2" in
  list) echo '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-18-4":[{"name":"Big","udid":"U1","state":"Booted"},{"name":"Pad","udid":"U3","state":"Booted"}]}}';;
  install) mkdir -p "$D/data"; rm -rf "$D/X.app"; cp -R "$4" "$D/X.app";;
  uninstall) rm -rf "$D";;
  get_app_container) if [ "$5" = data ]; then echo "$D/data"; else [ -d "$D/X.app" ] && echo "$D/X.app" || exit 1; fi;;
esac
X
cat > "$R/bin/maestro" <<'X'
#!/usr/bin/env bash
D="$FAKE/dev-$2/data"; f=$(basename "${@: -1}" .yaml); echo "$f $2" >> "$FAKE/flows"
[ ! -f "$FAKE/red-$f" ] || { echo "Assert x... FAILED"; exit 1; }
case "$f" in
  seed) [ -f "$FAKE/noseed" ] || { mkdir -p "$D/photos"; sqlite3 "$D/a.db" 'create table meals(x); insert into meals values(1),(2),(3)'; touch "$D/photos/1.jpg"; };;
  verify) [ ! -f "$FAKE/lose" ] || sqlite3 "$D/a.db" 'delete from meals where x=1'; [ ! -f "$FAKE/losephoto" ] || rm "$D/photos/1.jpg";;
esac; exit 0
X
cat > "$R/bin/npx" <<'X'
#!/usr/bin/env bash
[ "$1 $2" != "expo config" ] || node -e 'const c=JSON.parse(require("fs").readFileSync("app.json"));console.log(JSON.stringify(c.expo))'
X
chmod +x "$R"/bin/*
# App Store Connect giả: trạng thái ở $R/asc.json, mọi lệnh ghi được ghi lại ở $R/writes
cat > "$R/asc.js" <<'X'
const fs=require("fs"),F=process.env.FAKE;
require("http").createServer((q,s)=>{let b="";q.on("data",d=>b+=d).on("end",()=>{
 const st=JSON.parse(fs.readFileSync(F+"/asc.json")),u=new URL(q.url,"http://x"),p=u.pathname,send=(c,o)=>{s.statusCode=c;s.end(o?JSON.stringify(o):"")};
 if(!/^Bearer .+\..+\..+/.test(q.headers.authorization||""))return send(401,{errors:[{detail:"no token"}]});
 if(q.method!=="GET"){fs.appendFileSync(F+"/writes",`${q.method} ${p} ${b}\n`);return p.endsWith("relationships/build")?send(204):send(201,{data:{id:"new"}});}
 if(p==="/v1/apps/1")return send(200,{data:{attributes:{name:"App",bundleId:st.bundle}}});
 if(p.endsWith("/appStoreVersions")&&p.startsWith("/v1/apps"))return send(200,{data:st.versions.map(v=>({id:v.id,attributes:{versionString:v.v,appVersionState:v.s},relationships:{build:{data:v.b?{id:"b"+v.b}:null}}})),included:st.versions.filter(v=>v.b).map(v=>({type:"builds",id:"b"+v.b,attributes:{version:v.b}}))});
 if(p==="/v1/builds"){const n=u.searchParams.get("filter[version]"),x=st.builds.find(b=>b.n===n);return send(200,{data:x?[{id:"b"+n,attributes:{processingState:x.s}}]:[]});}
 if(p.endsWith("appStoreVersionLocalizations"))return send(200,{data:st.locales.map(l=>({id:"l-"+l,attributes:{locale:l}}))});
 if(p.startsWith("/v1/appStoreVersions/"))return send(200,{data:{},included:st.phase?[{type:"appStoreVersionPhasedReleases",id:"ph",attributes:{phasedReleaseState:st.phase,currentDayNumber:2}}]:[]});
 send(404,{errors:[{detail:"?"}]});
})}).listen(+process.argv[2]);
X
PORT=$((20000 + RANDOM % 20000)); node "$R/asc.js" $PORT & SRV=$!; export ASC_URL="http://127.0.0.1:$PORT"
asc() { node -e 'const fs=require("fs"),f=process.env.FAKE+"/asc.json",o=fs.existsSync(f)?JSON.parse(fs.readFileSync(f)):{};Object.assign(o,eval("("+process.argv[1]+")"));fs.writeFileSync(f,JSON.stringify(o))' "$1"; }
asc '{bundle:"x.y",versions:[{id:"v1",v:"1.0",s:"READY_FOR_DISTRIBUTION",b:"1"}],builds:[{n:"1",s:"VALID"}],locales:["en-US"],phase:null}'
openssl ecparam -name prime256v1 -genkey -noout 2>/dev/null | openssl pkcs8 -topk8 -nocrypt > "$R/k.p8"

cd "$P" || exit 2; git init -q .; git config user.email t@example.invalid; git config user.name t; git config commit.gpgsign false
mkdir -p docs scripts src e2e; cp "$T"/m5/docs/* docs/; cp "$T"/m5/scripts/* scripts/; cp "$T/m8/scripts/mobile.mjs" "$T/m9/scripts/release.mjs" scripts/
echo '.work/' > .gitignore; echo '{"scripts":{}}' > package.json; echo 'js: on, native: on' > src/crash.ts; echo '{"en-US":"Mới"}' > notes.json
printf 'KEY=appl_123\nURL="https://api"\n' > .env.production; for f in smoke seed verify; do echo "# $f" > e2e/$f.yaml; done
app() { echo "{\"expo\":{\"version\":\"$1\",\"ios\":{\"buildNumber\":\"$2\",\"bundleIdentifier\":\"x.y\",\"supportsTablet\":${3:-false}}}}" > app.json; }
cat > mobile.config.json <<J
{"bundleId":"x.y","devices":{"main":"Big","small":"Big","ipad":"Pad"},"app":["src"],"ui":["src"],"money":["src"],"smoke":"e2e/smoke.yaml","events":"e","build":"x"}
J
cat > release.config.json <<J
{"teamId":"T","ascAppId":"1","ascKeyId":"K","ascIssuerId":"I","ascKeyPath":"$R/k.p8","envFile":".env.production","envRules":{"KEY":"^appl_","URL":"^https://"},"simEnv":{"A":"1"},"install":"mkdir -p node_modules","buildSim":"[ ! -f \$FAKE/badbuild ] && mkdir -p b.app && ( [ -f \$FAKE/debug ] || touch b.app/main.jsbundle ) && xcrun simctl install \$UDID b.app","upload":"[ ! -f \$FAKE/badupload ] && echo up \$(git rev-parse HEAD) \$TEAM_ID >> \$FAKE/uploads","smoke":"e2e/smoke.yaml","seed":"e2e/seed.yaml","verify":"e2e/verify.yaml","data":{"tables":{"a.db":["meals"]},"dirs":["photos"]},"crash":{"js":{"file":"src/crash.ts","match":"js: on"},"native":{"file":"src/crash.ts","match":"native: on"},"remote":"[ \$KEY = appl_123 ] && [ ! -f \$FAKE/crashoff ]"},"notes":"notes.json"}
J
app 1.0 1; git add -A; git commit -qm v1; V1=$(git rev-parse HEAD); app 1.1 2; git add -A; git commit -qm v2
REL="node scripts/release.mjs" S="bash scripts/task.sh"
again() { git add -A; git commit -qm "$1"; }

echo "--- cổng"
expect 2 "release.mjs live" "gọi sai" $REL
expect 0 "1.0 (1)" "bản trên store" $REL live
expect 1 "chưa biết commit của bản trên store" "chưa có bản cũ" $REL check
expect 1 "bản trên store là 1.0 (1)" "baseline sai commit" $REL baseline HEAD
expect 0 "1.0 (1)" "baseline đúng" $REL baseline $V1
expect 0 "qua mọi cổng" "check" $REL check
echo "# ghi chú" >> e2e/seed.yaml; again flow; expect 0 "code app không đổi" "chỉ sửa flow thì không build lại" $REL check
expect 1 "" "app thường không chạy iPad" grep -q U3 "$R/flows"
expect 1 "" "gỡ bản Release sau khi kiểm" test -e "$R/dev-U1/X.app"
echo dở >> src/crash.ts; expect 0 "chưa commit" "nhắc thay đổi chưa commit" $REL check; git checkout -q src
touch "$R/crashoff"; expect 1 "đang tắt trên dashboard" "báo crash bị tắt từ xa" $REL check; rm "$R/crashoff"
touch "$R/red-smoke"; expect 1 "smoke bản Release đỏ" "smoke đỏ" $REL check; rm "$R/red-smoke"
touch "$R/red-verify"; expect 1 "tìm lại dữ liệu đỏ" "bản mới crash sau khi cài đè" $REL check; rm "$R/red-verify"
touch "$R/lose"; expect 1 "mất dữ liệu ở 'bảng meals': 3 → 2" "mất một phần dữ liệu" $REL check; rm "$R/lose"
touch "$R/losephoto"; expect 1 "mất dữ liệu ở 'file photos': 1 → 0" "mất ảnh" $REL check; rm "$R/losephoto"
touch "$R/noseed"; expect 1 "không chứng minh được gì" "flow seed không tạo dữ liệu" $REL check; rm "$R/noseed"
asc '{bundle:"other.app"}'; expect 1 "nhầm app hoặc tài khoản" "nhầm app" $REL check; asc '{bundle:"x.y"}'
asc '{builds:[{n:"2",s:"VALID"}]}'; expect 1 "đã có trên App Store Connect" "build number đã dùng" $REL check; asc '{builds:[]}'
sed -i.b 's/appl_123/test_123/' .env.production; rm .env.production.b; again k; expect 1 "KEY có giá trị không hợp" "khoá thử trong bản phát hành" $REL check
expect 0 "" "không in giá trị khoá" bash -c "! $REL check 2>&1 | grep -q test_123"
echo 'URL=https://api' > .env.production; again k; expect 1 "KEY đang trống" "thiếu khoá" $REL check; printf 'KEY=appl_123\nURL=https://api\n' > .env.production
echo 'js: on' > src/crash.ts; again c; expect 1 "báo crash loại 'native'" "thiếu báo crash native" $REL check; echo 'js: on, native: on' > src/crash.ts
echo '{"scripts":{"ota":"npx eas-cli@latest update --auto"}}' > package.json; again o; expect 1 "cấm OTA" "có eas update" $REL check; echo '{"scripts":{}}' > package.json
app 1.0 3; again a; expect 1 "không lớn hơn bản trên store" "version không tăng" $REL check
app 1.1 2 true; again a; expect 0 "smoke trên iPad" "app hỗ trợ iPad" $REL check
app 1.1 2; echo a > src/a; again a; touch "$R/badbuild"; expect 1 "build bản Release hỏng" "build hỏng" $REL check; rm "$R/badbuild"
touch "$R/debug"; expect 1 "không phải bản Release" "build nhầm bản Debug" $REL check; rm "$R/debug"

echo "--- check-harness"
H="bash $K/scripts/check-harness.sh"; mkdir -p h && cd h && git init -q . && mkdir -p .claude docs scripts/gates e2e/release && cp -R "$T/m5/agents" .claude/ && cp "$T"/m5/docs/* "$T"/m8/docs/* "$T"/m9/docs/* docs/ && cp "$T"/m5/scripts/* "$T"/m8/scripts/mobile.mjs "$T"/m9/scripts/* scripts/ && cp "$T"/m8/scripts/gates/* scripts/gates/ && cp "$T"/m8/e2e/* e2e/ && cp "$T"/m9/e2e/release/* e2e/release/ && cp "$T"/m8/mobile.config.json "$T"/m9/release.config.json . && cp "$T"/m9/settings-snippet.json .claude/settings.json
find . -name .git -prune -o -type f ! -name '*.mjs' ! -name '*.sh' -exec sed -i.b 's/{{[^}]*}}/x/g' {} +; find . -name '*.b' -delete; cat "$T"/m[589]/AGENTS-snippet.md > AGENTS.md; echo .work/ > .gitignore
expect 0 PASS "harness có M5, M8, M9" $H
rm .claude/settings.json; expect 1 "chưa chặn 'eas update'" "chưa chặn OTA" $H
cp "$T/m9/release.config.json" .; expect 1 "Còn placeholder trong file M9" "chưa điền cấu hình phát hành" $H; cd ..; rm -rf h

echo "--- upload"
op() { $S new $1 operation >/dev/null; for h in "Lời người dùng" "Xong khi" "Pre-flight"; do put .work/$1/task.md "$h" x; done
  set_ .work/$1/ops.md command "node scripts/release.mjs $2 $1"; set_ .work/$1/ops.md files "scripts/release.mjs"; for k in target dry_run rollback; do set_ .work/$1/ops.md $k x; done; }
okop() { set_ .work/$1/review.md files_ok yes; set_ .work/$1/review.md verdict pass; set_ .work/$1/review.md reviewed "$($S version $1)"; $S approve $1 ok >/dev/null; $S start $1 >/dev/null; }
op u1 upload; expect 1 "chưa qua cổng" "upload khi chưa check" $REL upload u1
$REL check >/dev/null; expect 0 "chưa upload gì" "upload chạy thử" $REL upload u1 --dry-run
expect 1 "chưa được duyệt" "upload khi chưa duyệt" $REL upload u1
expect 1 "" "chưa có gì được upload" test -e "$R/uploads"
okop u1; expect 0 "Đã upload" "upload" $REL upload u1
expect 0 "up $(git rev-parse HEAD) T" "upload đúng commit đã kiểm, đúng team" cat "$R/uploads"
expect 0 "ios-v1.1-b2" "gắn tag" git tag
expect 1 "đã chạy một lần" "upload lần hai cùng task" $REL upload u1
expect 1 "cần 'operation'" "task không phải operation" bash -c "$S new s1 small >/dev/null; $REL upload s1"

echo "--- gửi duyệt"
asc '{builds:[{n:"2",s:"PROCESSING"}]}'; op s2 submit
expect 1 "chưa có xác nhận mua thử" "gửi khi chưa mua thử" $REL submit s2 --dry-run
expect 2 "thiếu lời" "mua thử không có lời" $REL purchase-ok " "
expect 0 "1.1 (2)" "ghi mua thử" $REL purchase-ok "đã mua thử, ổn"
expect 1 "PROCESSING" "Apple chưa xử lý xong" $REL submit s2 --dry-run; asc '{builds:[{n:"2",s:"VALID"}]}'
expect 0 "chưa ghi gì" "gửi chạy thử" $REL submit s2 --dry-run
expect 1 "" "chạy thử không ghi gì lên store" test -e "$R/writes"
expect 1 "chưa được duyệt" "gửi khi chưa duyệt lần hai" $REL submit s2
expect 1 "ops.md không ghi đúng lệnh" "dùng task upload để gửi duyệt" $REL submit u1
asc '{locales:["en-US","vi"]}'; okop s2; expect 1 "thiếu ngôn ngữ vi" "thiếu ghi chú một ngôn ngữ" $REL submit s2; asc '{locales:["en-US"]}'; rm -f "$R/writes" .work/s2/release-ran.md
expect 0 "Đã gửi duyệt" "gửi duyệt" $REL submit s2
expect 0 '"releaseType":"MANUAL"' "người dùng tự bấm phát hành" cat "$R/writes"
expect 0 '"phasedReleaseState":"INACTIVE"' "bật phát hành dần" cat "$R/writes"
expect 0 '"whatsNew":"Mới"' "ghi có gì mới" cat "$R/writes"
expect 0 '"submitted":true' "bước cuối là gửi" tail -1 "$R/writes"
asc '{versions:[{id:"v2",v:"1.1",s:"WAITING_FOR_REVIEW",b:"2"},{id:"v1",v:"1.0",s:"READY_FOR_DISTRIBUTION",b:"1"}]}'; op s3 submit
expect 1 "WAITING_FOR_REVIEW" "đang chờ duyệt thì không gửi lại" $REL submit s3 --dry-run

echo "--- phát hành dần"
asc '{versions:[{id:"v2",v:"1.1",s:"READY_FOR_DISTRIBUTION",b:"2"}],phase:"ACTIVE"}'
expect 0 "ngày 2/7" "status" $REL status
op p1 pause; expect 0 "chưa đổi gì" "tạm dừng chạy thử" $REL pause p1 --dry-run
expect 1 "chưa được duyệt" "tạm dừng khi chưa duyệt" $REL pause p1
okop p1; expect 0 "Xong" "tạm dừng" $REL pause p1; expect 0 PAUSED "đã gửi lệnh tạm dừng" tail -1 "$R/writes"
expect 1 "không resume được" "chạy tiếp khi không tạm dừng" $REL resume p1 --dry-run
app 1.2 3; again n; expect 0 "qua mọi cổng" "bản sau dùng bản đã upload làm bản cũ" $REL check
echo "---"; [ $F -eq 0 ] && echo "PASS: $N ca" || { echo "FAIL: $F/$N ca"; exit 1; }
