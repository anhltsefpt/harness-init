#!/usr/bin/env bash
# Kiểm session-handoff.md đủ để phiên sau làm tiếp. Exit 0 = đủ; 1 = thiếu.
set -euo pipefail
cd "$(dirname "$0")/.."
H=session-handoff.md FAIL=0
bad() { FAIL=$((FAIL+1)); echo "❌ $1"; echo "   → $2"; }
[ -f "$H" ] || { echo "❌ thiếu $H"; echo "   → tạo lại theo mục Session Handoff trong AGENTS.md"; exit 1; }
part() { awk -v h="## $1" '{sub(/[ \t\r]+$/,"")} $0==h {on=1; next} /^## / {on=0} on && NF' "$H"; }
U=$(sed -n 's/^updated:[[:space:]]*//p' "$H" | head -1 | tr -d '[:space:]')
# Chỉ tính commit làm việc sau lần cuối biên bản được commit; bỏ qua merge.
L=$(git log -1 --format=%H -- "$H" 2>/dev/null || true)
C=$(git log -1 --no-merges --date=format-local:%Y-%m-%d --format=%cd ${L:+"$L..HEAD"} -- . ":(exclude)$H" 2>/dev/null || true)
# Chính biên bản: chừa một ngày cho trường hợp viết trước nửa đêm, commit sau.
[ -n "$C" ] || [ -z "$L" ] || C=$(perl -MPOSIX -e 'print strftime("%Y-%m-%d", localtime($ARGV[0]-86400))' -- "$(git log -1 --format=%ct "$L")")
# Ngày phải có thật và không ở tương lai (chừa một ngày cho lệch múi giờ).
if ! perl -MTime::Local -e '$ARGV[0] =~ /^(\d{4})-(\d\d)-(\d\d)$/ or exit 1; my $t = eval { timelocal(0,0,12,$3,$2-1,$1) } or exit 1; exit($t > time+129600)' -- "$U" 2>/dev/null; then
  bad "$H: dòng 'updated:' thiếu ngày hoặc ngày sai: '$U'" "ghi ngày hôm nay, dạng 'updated: 2026-01-31'"
elif [ -n "$C" ] && [[ "$U" < "$C" ]]; then
  bad "$H: cập nhật ngày $U, cũ hơn commit gần nhất ($C)" "viết lại biên bản theo việc đã làm sau đó, rồi đổi ngày"
fi
for p in "Yêu cầu còn mở (nguyên văn)" "Việc đang làm" "Bước kế tiếp" "Quyết định (và lý do)"; do
  [ -n "$(part "$p")" ] || bad "$H: mục '## $p' trống hoặc thiếu" "điền; không có thì ghi 'Không có'"
done
ROWS=0
if ! awk '{sub(/[ \t\r]+$/,"")} $0=="## Đang chờ" {f=1} END {exit !f}' "$H"; then
  bad "$H: thiếu mục '## Đang chờ'" "thêm lại mục và bảng; không chờ gì thì ghi 'Không có'"
fi
while IFS= read -r l; do
  if [ "$l" = ROW ]; then ROWS=$((ROWS+1)); continue; fi
  bad "$H: mục Đang chờ, $l" "dùng bảng 5 cột 'Chờ gì | Ai làm | Kết thúc khi | Kiểm bằng | Cách rẻ nhất để đi tiếp', điền đủ; không chờ gì thì ghi 'Không có'"
done < <(
  part "Đang chờ" | awk '
    function clean(s) {gsub(/^[ \t`*]+|[ \t.`*]+$/,"",s); return tolower(s)}
    {sub(/^[ \t]+/,""); sub(/[ \t\r]+$/,"")}
    /^\|[ \t:|-]+$/ {next}
    !/^\|/ {c=$0; sub(/^[-*][ \t]+/,"",c); if (clean(c)!="không có" && clean(c)!="không") print "\047" $0 "\047 không nằm trong bảng"; next}
    {r=$0; sub(/^\|/,"",r); sub(/\|$/,"",r); k=split(r,a,"|")}
    !head {head=1; h=r; gsub(/[ \t]/,"",h); if (h=="Chờgì|Ailàm|Kếtthúckhi|Kiểmbằng|Cáchrẻnhấtđểđitiếp") next; print "bảng thiếu dòng tiêu đề"}
    {print "ROW"; n=0
     for (i=1;i<=k;i++) {c=clean(a[i]); gsub(/[ \t?]+$/,"",c); if (c!="" && c!="-" && c!="tbd" && c!="n/a" && c!~/^(chưa|không) (rõ|biết)/) n++}
     if (n<5) print "dòng \047" $0 "\047 mới có " n " cột"}')
# Chỉ bắt cụm nói về trạng thái của việc, không bắt tên tính năng như "trạng thái chờ xử lý".
WAIT='(^|[-*:,;.(] *)((Đ|đ)ang |còn |vẫn )?([Cc]hờ|(Đ|đ)ợi|[Bb]ị chặn|[Bb]locked|[Ww]aiting)([ ,.;:]|$)|(đang|còn|phải) (chờ|đợi) |(chờ|đợi) [^,;.]+ (duyệt|trả lời|phản hồi|xác nhận)|[Ww]aiting (for|on) |[Bb]locked (on|by) '
if [ "$ROWS" -eq 0 ] && part "Việc đang làm" | sed -E 's/(trạng thái( đang)?|không|không còn|không phải|hết) (chờ|đợi)//g' | grep -qE "$WAIT"; then
  bad "$H: mục Việc đang làm có việc đang chờ nhưng bảng Đang chờ trống" "thêm một dòng vào bảng, kể cả khi chờ chính người dùng"
fi
IDS=$(part "Việc đang làm" | LC_ALL=C tr -c 'A-Za-z0-9._-' '\n' | sed 'p; s/[._-]*$//')
OPEN=0
for d in .work/*/; do
  [ -d "$d" ] || continue
  id=$(basename "$d")
  [ ! -f "$d/done.md" ] || continue
  OPEN=$((OPEN+1))
  printf '%s\n' "$IDS" | grep -qxF -- "$id" ||
    bad "task '$id' đang mở nhưng không có trong mục Việc đang làm" "ghi ID và bước đang dở; đã bỏ thì hỏi người dùng rồi xoá $d"
done
if [ "$OPEN" -gt 0 ] && ! part "Bước kế tiếp" | grep -qvE '^[-* ]*(Không có|Chưa có việc nào|Chưa có|Không)[. ]*$'; then
  bad "$H: còn $OPEN task mở mà Bước kế tiếp chưa có việc" "ghi việc đầu tiên phiên sau phải làm"
fi
[ "$FAIL" -eq 0 ] && { echo "PASS: phiên sau làm tiếp được"; exit 0; }
echo "FAIL: $FAIL mục"; exit 1
