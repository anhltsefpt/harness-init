#!/usr/bin/env bash
# Vòng lặp theo mục tiêu, dùng cùng docs/LOOP.md.
#   loop.sh new <tên>
#   loop.sh approve <tên> "<nguyên văn lời duyệt>"      duyệt goal.md; duyệt lại = cho chạy thêm từ đây
#   loop.sh next <tên>                                  mở vòng kế: 0 = làm đi; 10 = đã đạt; 11 = dừng, báo người dùng
#   loop.sh status <tên>                                xem đang ở đâu, không mở vòng
#   loop.sh record <tên> <done|progress|stuck> "<đã làm>" "<điều mới học>"   chạy lệnh kiểm, ghi vòng, rồi chạy tiếp hay dừng như next
# Exit khác: 1 = còn thiếu; 2 = gọi sai.
set -euo pipefail
usage() { sed -n '3,7p' "$0" | sed 's/^# *//' >&2; exit 2; }
cd "$(dirname "$0")/.."
[ $# -ge 2 ] || usage
CMD=$1 NAME=$2
case "$NAME" in *[!A-Za-z0-9._-]*|.*|"") echo "tên '$NAME' không hợp lệ; dùng chữ không dấu, số, '.', '_', '-'" >&2; exit 2;; esac
D=".work/loop-$NAME" G=".work/loop-$NAME/goal.md" A=".work/loop-$NAME/approval.md" T=".work/loop-$NAME/state.tsv" O=".work/loop-$NAME/open"
field() { [ -f "$1" ] || return 0; awk -v k="$2:" 'index($0,k)==1 {v=substr($0,length(k)+1); gsub(/^[ \t]+|[ \t\r]+$/,"",v); print v; exit}' "$1"; }
line() { printf '%s' "$1" | tr '\r\n\t' '   ' | sed 's/^ *//;s/ *$//'; }

if [ "$CMD" = new ]; then
  git check-ignore -q "$G" || { echo ".work/ chưa được gitignore. Sửa: thêm dòng '.work/' vào .gitignore cạnh thư mục scripts/" >&2; exit 1; }
  [ ! -e "$D" ] || { echo "$D đã có. Chạy tiếp vòng đó, hoặc dùng tên khác" >&2; exit 1; }
  mkdir -p "$D"
  cat > "$G" <<'X'
check: 
files: 
may_change: không
commit: không
check_minutes: 10
max_rounds: 8
max_minutes: 120
pass_streak: 1

## Mục tiêu

## Không được làm
- push, merge, deploy, xoá dữ liệu, đổi schema hay cấu hình production
- sửa test, nới ngưỡng, bỏ qua case để lệnh kiểm xanh
X
  echo "Đã tạo $G"; exit 0
fi
[ -f "$G" ] || { echo "Không thấy $G. Sửa: bash scripts/loop.sh new $NAME" >&2; exit 1; }
FAIL=0
bad() { FAIL=$((FAIL+1)); echo "❌ $1"; echo "   → $2"; }
CHECK=$(field "$G" check)
[ -n "$CHECK" ] || bad "goal.md: 'check:' đang trống" "ghi lệnh exit 0 khi và chỉ khi đã đạt mục tiêu"
for k in check_minutes max_rounds max_minutes pass_streak; do
  v=$(field "$G" $k); case "$v" in ""|*[!0-9]*|0*) bad "goal.md: $k là '$v'" "ghi số nguyên từ 1";; esac
done
list() { field "$G" "$1" | tr ',' '\n' | awk '{gsub(/^[ \t`]+|[ \t`]+$/,"")} NF && tolower($0) != "không" {sub(/^\.\//,""); print}'; }
[ -n "$(field "$G" files)" ] || bad "goal.md: 'files:' đang trống" "ghi file quyết định đạt hay chưa (script kiểm, ngưỡng, test), cách nhau bằng dấu phẩy, kể cả file gọi gián tiếp; không có thì ghi 'không'"
while IFS= read -r f; do [ -f "$f" ] || bad "goal.md: files có '$f' nhưng không thấy file này" "ghi đường dẫn tính từ gốc project"; done < <(list files)
# Chỉ xét lúc duyệt: file sinh ra trong lúc làm thì không tính.
[ "$CMD" != approve ] || for w in $(printf '%s' "$CHECK" | tr -d "\"'\`" | tr ';|&()<>=' '         ' | tr -d '*?['); do
  w=${w#./}
  if [ -f "$w" ] && ! { list files; list may_change; } | grep -qxF -- "$w"; then
    bad "goal.md: lệnh kiểm dùng '$w' nhưng 'files:' không ghi" "thêm vào 'files:' để khoá; nếu chính file này là việc phải sửa thì ghi vào 'may_change:'"; fi
done
case "$(field "$G" commit)" in có|không) ;; *) bad "goal.md: commit là '$(field "$G" commit)'" "ghi 'có' hoặc 'không': mỗi vòng được commit cục bộ hay không";; esac
for p in "Mục tiêu" "Không được làm"; do
  awk -v h="## $p" '{sub(/[ \t\r]+$/,"")} $0==h {on=1; next} /^## / {on=0} on && NF {f=1} END {exit !f}' "$G" || bad "goal.md: mục '## $p' trống" "điền trước khi đưa người dùng duyệt"
done
[ "$FAIL" -eq 0 ] || exit 1
[ -f "$T" ] || : > "$T"
K="$D/checking"
if [ -f "$K" ] && kill -0 "$(cat "$K")" 2>/dev/null; then
  echo "Đang chạy lệnh kiểm (PID $(cat "$K")). Đợi nó xong rồi đọc kết quả, đừng gọi lại"; exit 1
fi
rm -f "$K"
last_round() { awk -F'\t' 'END {print NR ? $1 : 0}' "$T"; }
goal_sha() { { git hash-object --no-filters -- "$G"; list files | while IFS= read -r f; do echo "$f $(git hash-object --no-filters -- "$f")"; done; } | git hash-object --stdin; }
run_check() { # $1 = file log; đặt RC. Bị ngắt thì dừng cả tiến trình con và không ghi vòng.
  RC=0
  (set -C; echo $$ > "$K") 2>/dev/null || { echo "Một lệnh kiểm khác vừa bắt đầu; đợi nó xong"; exit 1; }
  trap 'rm -f "$K"' EXIT
  perl -e 'my $t=shift; my $p; my $end=sub{if($p){kill 9,-$p; kill 9,$p; waitpid $p,0}; exit shift};
    $SIG{INT}=$SIG{TERM}=$SIG{HUP}=sub{$end->(1)}; $SIG{ALRM}=sub{$end->(124)};
    $p=fork; die "fork" unless defined $p;
    if(!$p){$SIG{$_}="DEFAULT" for qw(INT TERM HUP ALRM); setpgrp(0,0); exec @ARGV; exit 127}
    setpgrp($p,$p); alarm $t; waitpid $p,0; exit(($? & 127) ? 1 : $?>>8)' \
    "$(( $(field "$G" check_minutes) * ${LOOP_MINUTE:-60} ))" bash -o pipefail -c "$CHECK" > "$1" 2>&1 < /dev/null &
  local p=$!
  trap 'kill -TERM '$p' 2>/dev/null || true; wait '$p' 2>/dev/null || true; echo "Bị ngắt khi đang chạy lệnh kiểm; chưa ghi gì. Chạy lại lệnh vừa rồi, ở chế độ nền nếu lệnh kiểm lâu" >&2; exit 1' INT TERM HUP
  wait $p || RC=$?
  trap - INT TERM HUP; rm -f "$K"; trap - EXIT
}

if [ "$CMD" = approve ]; then
  W=$(line "${3:-}"); [ -n "$W" ] || { echo "thiếu lời duyệt; chép nguyên văn lời người dùng" >&2; exit 2; }
  if [ ! -s "$T" ]; then
    run_check "$D/round-0.log"
    case $RC in
      0) echo "❌ lệnh kiểm đã xanh khi chưa làm gì"; echo "   → lệnh kiểm chưa đo đúng mục tiêu: sửa nó, hoặc mục tiêu đã đạt sẵn"; exit 1;;
      124|126|127) echo "❌ lệnh kiểm không dùng được (exit $RC; 124 là quá giờ). Log: $D/round-0.log"; echo "   → sửa 'check:' hoặc 'check_minutes:' rồi approve lại"; exit 1;;
    esac
  fi
  rm -f "$O"
  printf 'words: %s\nsha: %s\nfrom_round: %s\nat: %s\n' "$W" "$(goal_sha)" "$(last_round)" "$(date +%s)" > "$A"
  rm -f "$D/done.md"; echo "Đã ghi lời duyệt"
  if [ -n "$(list files)" ]; then echo "File bị khoá: $(list files | tr '\n' ' ')"
  else echo "⚠️  Không file nào bị khoá: test hoặc script kiểm có thể bị sửa mà không phải duyệt lại. Nói rõ điều này với người dùng"; fi
  exit 0
fi
[ "$(field "$A" sha)" = "$(goal_sha)" ] || { echo "❌ goal.md chưa được duyệt, hoặc nó hay file trong files: đã đổi sau khi duyệt"; echo "   → đưa người dùng xem, rồi: loop.sh approve $NAME \"<nguyên văn lời duyệt>\""; exit 1; }

# state.tsv: vòng, giờ, lời báo, exit của lệnh kiểm, đã làm, điều mới học
decide() {
  local mins; mins=$(( ($(date +%s) - $(field "$A" at)) / 60 ))
  awk -F'\t' -v from="$(field "$A" from_round)" -v maxr="$(field "$G" max_rounds)" -v need="$(field "$G" pass_streak)" \
    -v mins="$mins" -v maxm="$(field "$G" max_minutes)" -v cm="$(field "$G" check_minutes)" '
    function norm(s) {s=tolower(s); gsub(/[ \t.,;:!]+/," ",s); sub(/^ /,"",s); sub(/ $/,"",s); return s}
    function blank(s) {return s=="" || s ~ /^(-|none|nothing|nothing new|n\/a)$/ || s ~ /^(không|chưa)( có| thấy| học| biết| rõ| phát hiện)*( được| thêm| điều| gì| mới)*$/}
    $3=="interrupted" {if ($1>from) n++; next}
    {l=norm($6); no=blank(l); dup=(no || (l in seen)); seen[l]=1; if (!no) learned=learned "  - vòng " $1 ": " $6 "\n"}
    $1>from {n++; m++; streak=($4==0)?streak+1:0; stuck=($3=="stuck")?stuck+1:0; ex=$4; claim=$3; d=dup}
    function stop(why) {print "STOP: " why; code=11}
    END {
      if (m && streak>=need) {print "DONE: lệnh kiểm xanh " streak " lần liên tiếp"; code=10}
      else if (m && ex==124) stop("lệnh kiểm chạy quá " cm " phút; sửa lệnh kiểm trước")
      else if (m && (ex==126 || ex==127)) stop("lệnh kiểm không chạy được (exit " ex ")")
      else if (stuck>=2) stop("kẹt hai vòng liền")
      else if (m && ex!=0 && d) stop("vòng vừa rồi không cho thấy điều gì mới")
      else if (n>=maxr) stop("đã hết " maxr " vòng")
      else if (mins>=maxm) stop("đã hết " maxm " phút")
      else {
        hi=(!m || claim=="stuck")
        print "CONTINUE: vòng " NR+1 " (" n+0 "/" maxr " vòng, " mins "/" maxm " phút)"
        print "model/effort: " (hi ? "opus / xhigh" : "sonnet / medium")
        if (m && ex==0) print "Lệnh kiểm đang xanh " streak "/" need " lần: vòng này chỉ kiểm lại, đừng sửa thêm"
      }
      if (learned!="") printf "Đã học:\n%s", learned
      exit code
    }' "$T"
}
finish() { local rc=0; decide || rc=$?; if [ $rc -eq 10 ]; then date '+done: %Y-%m-%d %H:%M' > "$D/done.md"; fi; exit $rc; }

case "$CMD" in
  next)
    if [ -f "$O" ]; then
      N=$(( $(last_round) + 1 )); echo "Vòng $N đã mở mà không có kết quả: tính là một vòng bị ngắt"
      printf '%s\t%s\tinterrupted\t-\t\t\n' "$N" "$(date '+%Y-%m-%d %H:%M')" >> "$T"; rm -f "$O"
    fi
    rc=0; OUT=$(decide) || rc=$?
    if [ $rc -eq 0 ]; then date > "$O"; echo "$OUT"; exit 0; fi
    finish;;
  status)
    if [ -f "$O" ]; then echo "Vòng $(( $(last_round) + 1 )) đang mở từ $(cat "$O"). Xem git status, làm nốt rồi record; record vẫn được kiểm dù đã hết giờ"; decide || true; exit 0; fi
    finish;;
  record)
    [ $# -eq 5 ] || usage
    case "$3" in done|progress|stuck) ;; *) echo "lời báo '$3' không hợp lệ; dùng done, progress hoặc stuck" >&2; exit 2;; esac
    rc=0; OUT=$(decide) || rc=$?
    [ $rc -eq 0 ] || [ -f "$O" ] || { echo "Không ghi thêm vòng: vòng lặp đã dừng"; echo "$OUT"; exit $rc; }
    N=$(( $(last_round) + 1 )); LOG="$D/round-$N.log"
    run_check "$LOG"; rc=$RC
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$N" "$(date '+%Y-%m-%d %H:%M')" "$3" "$rc" "$(line "$4")" "$(line "$5")" >> "$T"; rm -f "$O"
    echo "Vòng $N: báo '$3', lệnh kiểm exit $rc (log: $LOG)"
    [ "$3" != done ] || [ $rc -eq 0 ] || echo "Báo xong nhưng lệnh kiểm đỏ: chưa tính là đạt"
    finish;;
  *) usage;;
esac
