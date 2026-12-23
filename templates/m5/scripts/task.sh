#!/usr/bin/env bash
# Mở và kiểm một task theo docs/WORKFLOW.md. Exit 0 = được; 1 = còn thiếu; 2 = gọi sai.
#   task.sh new <id> <small|feature|bug|refactor|operation> [high]
#   task.sh approve <id> "<nguyên văn lời duyệt>"   duyệt plan.md, repro.md hoặc ops.md đúng bản hiện tại
#   task.sh waive <id> "<nguyên văn lời người dùng>"   người dùng chấp nhận finding còn mở ở bản hiện tại
#   task.sh version <id>                            bản mà reviewer phải đọc
#   task.sh start <id>                              chỉ operation: gọi ngay trước khi chạy lệnh, mỗi task một lần
#   task.sh check <id> <build|done>
#   task.sh size <id>                               ghi và in cỡ thay đổi qua từng vòng
set -euo pipefail
usage() { sed -n '3,9p' "$0" | sed 's/^# *//' >&2; exit 2; }
cd "$(dirname "$0")/.."
git rev-parse --git-dir >/dev/null 2>&1 || { echo "Phải nằm trong một git repo. Sửa: git init" >&2; exit 2; }
[ $# -ge 2 ] || usage
CMD=$1 ID=$2 ARG=${3:-}
case "$ID" in *[!A-Za-z0-9._-]*|.*|"") echo "id '$ID' không hợp lệ; dùng chữ không dấu, số, '.', '_', '-', ví dụ: import-csv" >&2; exit 2;; esac
D=".work/$ID"
# File ghi trạng thái, được phép đổi sau khi review.
RECORDS=(':(exclude)feature_list.json' ':(exclude)session-handoff.md' ':(exclude)claude-progress.md')

if [ "$CMD" = new ]; then
  RISK=${4:-normal}
  case "$ARG" in small|feature|bug|refactor) ;; operation) RISK=high;; *) echo "loại '$ARG' không hợp lệ; dùng small, feature, bug, refactor hoặc operation" >&2; exit 2;; esac
  case "$RISK" in normal|high) ;; *) echo "rủi ro '$RISK' không hợp lệ; bỏ trống hoặc ghi high" >&2; exit 2;; esac
  [ "$ARG/$RISK" != small/high ] || { echo "rủi ro cao không được là small; dùng feature, bug, refactor hoặc operation" >&2; exit 2; }
  git check-ignore -q "$D/task.md" || { echo ".work/ chưa được gitignore. Sửa: thêm dòng '.work/' vào .gitignore cạnh thư mục scripts/" >&2; exit 1; }
  [ ! -e "$D" ] || { echo "$D đã có. Làm tiếp task đó, hoặc dùng id khác, ví dụ: $ID-2" >&2; exit 1; }
  mkdir -p "$D"
  if [ "$ARG" = small ]; then
    printf 'kind: small\nrisk: normal\nskip_plan_because: \nverified: \nbase: %s\n\n## Lời người dùng\n' "$(git rev-parse --verify -q HEAD || true)" > "$D/task.md"
    echo "Đã tạo $D/task.md"; exit 0
  fi
  {
    printf 'kind: %s\nrisk: %s\n' "$ARG" "$RISK"
    [ "$ARG" != refactor ] || echo 'guard_checks: '
    printf '\n## Lời người dùng\n\n## Goal\n\n## Xong khi\n\n## Pre-flight\n'
  } > "$D/task.md"
  case "$ARG" in
    feature) : > "$D/plan.md";;
    bug) printf 'reproduced: \ncommand: \n\n## Đã xác lập\n\n## Suy đoán\n' > "$D/repro.md";;
    operation) printf 'command: \nfiles: \ntarget: \ndry_run: \nrollback: \n' > "$D/ops.md";;
  esac
  [ "$ARG" != operation ] || echo 'files_ok: ' > "$D/review.md"
  [ "$RISK" != high ] || printf 'reviewed: \nverdict: \n\n| id | mức | chỗ | vấn đề | action |\n|---|---|---|---|---|\n' >> "$D/review.md"
  printf '| check | commit | loại | bằng chứng | điều mới thấy |\n|---|---|---|---|---|\n' > "$D/checks.md"
  printf '## Kiểm chứng\n\n## Đã tự quyết\n\n## Chưa làm\n' > "$D/report.md"
  echo "Đã tạo $D"; exit 0
fi

[ -f "$D/task.md" ] || { echo "Không thấy $D/task.md. Sửa: bash scripts/task.sh new $ID <loại>" >&2; exit 1; }
FAIL=0
bad() { FAIL=$((FAIL+1)); echo "❌ $1"; echo "   → $2"; }
field() { [ -f "$1" ] || return 0; awk -v k="$2:" 'index($0,k)==1 {v=substr($0,length(k)+1); gsub(/^[ \t]+|[ \t\r]+$/,"",v); print v; exit}' "$1"; }
filled() { [ -f "$1" ] && awk -v h="## $2" '{sub(/[ \t\r]+$/,"")} $0==h {on=1; next} /^## / {on=0} on && NF {f=1} END {exit !f}' "$1"; }
need_field() { [ -n "$(field "$1" "$2")" ] || bad "$1: '$2:' đang trống" "$3"; }
need_part() { filled "$1" "$2" || bad "$1: mục '## $2' đang trống hoặc thiếu" "$3"; }
KIND=$(field "$D/task.md" kind) RISK=$(field "$D/task.md" risk)
case "$KIND" in feature) DOC=plan.md;; bug) DOC=repro.md;; operation) DOC=ops.md;; *) DOC=;; esac
sha() { if [ -f "$1" ]; then git hash-object --no-filters -- "$1"; else echo "không có file"; fi; }
ops_files() { field "$D/ops.md" files | tr ',' '\n' | awk '{gsub(/^[ \t`]+|[ \t`]+$/,"")} NF && tolower($0) != "không" {sub(/^\.\//,""); print}'; }
version() { if [ "$KIND" = operation ]; then
    { sha "$D/ops.md"; ops_files | while IFS= read -r f; do echo "$f $(sha "$f")"; done; } | git hash-object --stdin; else git rev-parse --verify -q HEAD || echo "chưa có commit"; fi; }
doc_sha() { if [ "$KIND" = operation ]; then version; else sha "$D/$DOC"; fi; }
approved() { [ -n "$(field "$D/approval.md" words)" ] && [ "$(field "$D/approval.md" sha)" = "$(doc_sha)" ]; }
need_approval() {
  approved && return 0
  if [ -f "$D/approval.md" ]; then bad "$DOC (hoặc file nó chạy) đã đổi sau khi được duyệt" "cho người dùng xem phần đổi, họ đồng ý thì chạy lại: task.sh approve $ID \"<lời duyệt>\""
  else bad "$DOC chưa được duyệt" "$1; họ nói rõ là làm thì chạy: task.sh approve $ID \"<nguyên văn lời duyệt>\""; fi
}
same_version() { # $1=bản đã đọc; đúng khi phần chênh chỉ là file ghi trạng thái
  [ "$1" = "$(version)" ] && return 0
  [ "$KIND" != operation ] && [ -n "$1" ] && [ "$(git rev-parse --verify -q "$1^{commit}")" = "$1" ] &&
    git diff --quiet "$1" HEAD -- :/ "${RECORDS[@]}"
}
need_review() {
  [ "$KIND" != operation ] || [ "$(field "$D/review.md" files_ok)" = yes ] || bad "review.md: files_ok chưa là 'yes'" "reviewer phải xác nhận 'files:' trong ops.md có đủ mọi file lệnh chạy tới, kể cả gọi gián tiếp"
  if [ -n "$(field "$D/waiver.md" words)" ] && same_version "$(field "$D/waiver.md" version)" &&
    [ "$(field "$D/waiver.md" review)" = "$(sha "$D/review.md")" ]; then return 0; fi
  local v r; v=$(field "$D/review.md" verdict); r=$(field "$D/review.md" reviewed)
  [ "$v" = pass ] || bad "review.md: verdict là '$v', cần 'pass'" "xử lý finding rồi cho reviewer đọc lại; người dùng chấp nhận để nguyên thì: task.sh waive $ID \"<lời họ>\""
  same_version "$r" || bad "review.md: reviewed là '$r', bản hiện tại là '$(version)'" "cho reviewer đọc phần chênh rồi ghi lại 'reviewed:' bằng sha đầy đủ từ task.sh version $ID"
}
one_line() { printf '%s' "$1" | tr '\r\n' '  '; }

case "$CMD" in
  version) version; exit 0;;
  size)
    B=$(field "$D/base.md" commit)
    git rev-parse --verify -q "$B^{commit}" >/dev/null || { echo "chưa có mốc bắt đầu; mốc được ghi khi 'task.sh check $ID build' qua lần đầu" >&2; exit 1; }
    N=$(git diff --shortstat "$B" -- :/ "${RECORDS[@]}" | sed 's/^ *//')
    U=$(git ls-files --others --exclude-standard -- :/ | wc -l | tr -d ' ')
    echo "$(date '+%Y-%m-%d %H:%M') | ${N:-chưa đổi gì}; $U file mới chưa vào git" >> "$D/size.md"; cat "$D/size.md"; exit 0;;
  approve)
    [ -n "${ARG//[[:space:]]/}" ] || { echo "thiếu lời duyệt; chép nguyên văn lời người dùng" >&2; exit 2; }
    [ -n "$DOC" ] || { echo "loại '$KIND' không cần duyệt" >&2; exit 2; }
    [ -s "$D/$DOC" ] || { echo "$D/$DOC đang trống, chưa có gì để duyệt" >&2; exit 1; }
    if [ "$KIND" = operation ]; then need_review
      [ "$FAIL" -eq 0 ] || { echo "Chưa ghi lời duyệt: người dùng phải thấy kết quả review trước khi duyệt"; exit 1; }; fi
    printf 'words: %s\nfile: %s\nsha: %s\n' "$(one_line "$ARG")" "$DOC" "$(doc_sha)" > "$D/approval.md"
    echo "Đã ghi lời duyệt cho $DOC"; exit 0;;
  waive)
    [ -n "${ARG//[[:space:]]/}" ] || { echo "thiếu lời người dùng" >&2; exit 2; }
    [ "$(field "$D/review.md" verdict)" = revise ] || { echo "chỉ bỏ qua được khi review.md có 'verdict: revise'; đang là '$(field "$D/review.md" verdict)'" >&2; exit 1; }
    same_version "$(field "$D/review.md" reviewed)" || { echo "reviewer chưa đọc bản hiện tại ($(version)). Sửa: cho đọc lại rồi mới waive" >&2; exit 1; }
    printf 'words: %s\nversion: %s\nreview: %s\n' "$(one_line "$ARG")" "$(version)" "$(sha "$D/review.md")" > "$D/waiver.md"
    echo "Đã ghi. Nêu các finding còn mở trong mục 'Chưa làm' của báo cáo"; exit 0;;
  check) case "$ARG" in build|done) ;; *) usage;; esac;;
  start) [ "$KIND" = operation ] || { echo "loại '$KIND' không dùng start; dùng: task.sh check $ID build" >&2; exit 2; }; ARG=build;;
  *) usage;;
esac

case "$RISK" in normal|high) ;; *) bad "task.md: risk là '$RISK'" "dùng 'normal' hoặc 'high'";; esac
need_part "$D/task.md" "Lời người dùng" "chép nguyên văn yêu cầu của người dùng"
if [ "$KIND" != small ]; then
  need_part "$D/task.md" "Xong khi" "viết ít nhất một điều kiện đúng/sai được"
  need_part "$D/task.md" "Pre-flight" "ghi lệnh đã thử để chắc rằng kiểm và giao được, kèm kết quả"
fi
case "$KIND" in
  small)
    need_field "$D/task.md" skip_plan_because "nêu chỗ duy nhất sẽ sửa"
    [ "$RISK" != high ] || bad "task.md: kind 'small' đi cùng risk 'high'" "rủi ro cao không được bỏ bước; mở task mới: task.sh new $ID-2 <feature|bug|refactor|operation> high"
    [ "$ARG" != done ] || need_field "$D/task.md" verified "ghi đã kiểm bằng gì và thấy gì";;
  feature) need_approval "viết plan.md rồi đưa người dùng";;
  bug)
    R=$(field "$D/repro.md" reproduced)
    case "$R" in
      yes) need_field "$D/repro.md" command "ghi lệnh hoặc các bước tái hiện";;
      no) need_approval "chưa tái hiện được: hỏi người dùng có vẫn muốn sửa không";;
      *) bad "repro.md: reproduced là '$R'" "chạy reproducer rồi ghi 'yes' hoặc 'no'";;
    esac;;
  refactor) need_field "$D/task.md" guard_checks "ghi lệnh check sẽ đỏ khi hành vi đổi (không tính type và lint)";;
  operation)
    need_field "$D/ops.md" command "ghi đúng lệnh sẽ chạy"
    need_field "$D/ops.md" files "ghi các file trong repo mà lệnh chạy hoặc đọc, cách nhau bằng dấu phẩy; không có thì ghi 'không'"
    while IFS= read -r f; do [ -f "$f" ] || bad "ops.md: files có '$f' nhưng không thấy file này" "ghi đường dẫn tính từ gốc project"; done < <(ops_files)
    for w in $(field "$D/ops.md" command | tr -d "\"'\`" | tr ';|&()<>=' '         ' | tr -d '*?['); do
      w=${w#./}
      if [ -f "$w" ] && ! ops_files | grep -qxF -- "$w"; then bad "ops.md: lệnh dùng '$w' nhưng 'files:' không ghi" "thêm vào 'files:' để lời duyệt gắn với đúng nội dung file"; fi
    done
    if [ "$ARG" = build ] && [ -f "$D/ran.md" ]; then bad "lệnh này đã được chạy ($(field "$D/ran.md" started))" "kiểm điều gì đã có hiệu lực; muốn chạy lại thì mở task mới, review và duyệt lại"; fi
    if [ "$ARG" = done ] && [ ! -f "$D/ran.md" ]; then bad "chưa có dấu là lệnh đã chạy" "gọi 'task.sh start $ID' ngay trước khi chạy lệnh"; fi
    need_field "$D/ops.md" target "ghi môi trường và phạm vi, ví dụ: production, bảng users, 12 dòng"
    need_field "$D/ops.md" dry_run "ghi lệnh chạy thử và kết quả; không thử được thì ghi lý do"
    need_field "$D/ops.md" rollback "ghi cách khôi phục và đã thử chưa; không khôi phục được thì nói rõ"
    need_review
    need_approval "đưa ops.md và kết quả review cho người dùng";;
  *) bad "task.md: kind là '$KIND'" "dùng small, feature, bug, refactor hoặc operation";;
esac

if [ "$ARG" = done ] && [ "$KIND" != small ]; then
  need_part "$D/report.md" "Kiểm chứng" "ghi bảng điều kiện, lệnh và kết quả"
  need_part "$D/report.md" "Đã tự quyết" "liệt kê; không có thì ghi 'Không'"
  need_part "$D/report.md" "Chưa làm" "liệt kê; không có thì ghi 'Không'"
  if [ -f "$D/checks.md" ]; then
    while IFS= read -r l; do bad "checks.md: $l" "mỗi dòng cần một loại (own-regression, baseline-blocked, suspected-flake, unknown) và bằng chứng ở cột ngay sau"; done < <(
      awk -F'|' 'NR>2 && NF>2 {ok=0
        for (i=2;i<NF;i++) {c=$i; gsub(/[ \t`]/,"",c); if (c ~ /^(own-regression|baseline-blocked|suspected-flake|unknown)$/) {e=$(i+1); gsub(/[ \t\r]/,"",e); if (e!="") ok=1; break}}
        if (!ok) print "dòng " NR " thiếu loại hợp lệ hoặc thiếu bằng chứng"}' "$D/checks.md")
  fi
  if [ "$RISK" = high ] && [ "$KIND" != operation ]; then
    need_review
    DIRTY=$(git status --porcelain -- :/ "${RECORDS[@]}")
    [ -z "$DIRTY" ] || bad "còn thay đổi chưa commit, reviewer chưa đọc phần này: $(printf '%s\n' "$DIRTY" | head -10 | cut -c4- | tr '\n' ' ')" "file của task này thì commit rồi cho review phần chênh; file của việc khác thì KHÔNG bỏ hay commit hộ, hỏi người dùng"
  fi
fi

# Cổng trước khi viết code, của module khác: mỗi file scripts/gates/build/*.sh nhận <id>. Chỉ cho feature.
if [ "$KIND" = feature ] && [ "$ARG" = build ]; then
  for g in scripts/gates/build/*.sh; do
    [ -f "$g" ] || continue
    bash "$g" "$ID" || bad "$g chưa đạt" "làm theo các dòng ngay trên"
  done
fi

# Story: mỗi lúc một story, và mọi story đã làm phải còn chạy được. Repo không có story thì bỏ qua.
if [ "$KIND" = feature ] && [ -f scripts/story.py ] && [ "$FAIL" -eq 0 ]; then
  if [ "$ARG" = build ]; then S=start; else S=gate; fi
  python3 scripts/story.py "$S" "$ID" || bad "story chưa đạt" "làm theo các dòng ngay trên"
fi

# Cổng thêm của module khác: mỗi file scripts/gates/*.sh nhận <id>, exit khác 0 là chưa đạt.
if [ "$ARG" = done ] && [ "$KIND" != operation ]; then
  for g in scripts/gates/*.sh; do
    [ -f "$g" ] || continue
    bash "$g" "$ID" || bad "$g chưa đạt" "làm theo các dòng ngay trên"
  done
fi

if [ "$FAIL" -eq 0 ]; then
  if [ "$ARG" = build ] && [ ! -f "$D/base.md" ]; then echo "commit: $(git rev-parse --verify -q HEAD || true)" > "$D/base.md"; fi
  if [ "$ARG" = build ]; then rm -f "$D/done.md"; fi  # mở lại task
  if [ "$ARG" = done ]; then date '+done: %Y-%m-%d %H:%M' > "$D/done.md"; fi
  if [ "$CMD" = start ]; then printf 'started: %s\n' "$(date '+%Y-%m-%d %H:%M:%S %z')" > "$D/ran.md"; fi
  echo "PASS: $ID qua cổng $ARG"; exit 0
fi
if [ "$ARG" = done ]; then rm -f "$D/done.md"; fi
echo "FAIL: $FAIL mục"; exit 1
