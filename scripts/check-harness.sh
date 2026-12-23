#!/usr/bin/env bash
# Nghiệm thu tĩnh cho harness. Chạy ở gốc project. Exit 0 = qua hết.
#   check-harness.sh            harness vừa tạo (mọi feature phải not-started)
#   check-harness.sh --in-use   harness đang dùng (feature pass phải có evidence và testedAt)
set -uo pipefail
export MODE=${1:-new}
case "$MODE" in new|--in-use) ;; *) echo "Dùng: $0 [--in-use]" >&2; exit 2;; esac
FAIL=0
ok()  { echo "✅ $1"; }
bad() { echo "❌ $1"; FAIL=$((FAIL+1)); }

# 1. Không sót placeholder {{...}}
targets=$(ls -d AGENTS.md CLAUDE.md docs *.md *.json *.sh scripts .claude/agents 2>/dev/null | sort -u || true)
if [ -n "$targets" ] && hits=$(grep -rnIE '(^|[^$])\{\{' $targets 2>/dev/null) && [ -n "$hits" ]; then
  bad "Còn placeholder {{...}}:"; echo "$hits" | head -20
else ok "Không còn placeholder {{...}}"; fi

# 2. feature_list.json hợp lệ, mọi status not-started, evidence/testedAt rỗng
if [ -f feature_list.json ]; then
  r=$(python3 - <<'PY'
import json,os,sys
try: d=json.load(open("feature_list.json"))
except Exception as e: print("PARSE", e); sys.exit()
fs=d.get("features",[])
if not fs: print("EMPTY"); sys.exit()
if os.environ["MODE"]=="new":
    badf=[f.get("id","?") for f in fs if f.get("status")!="not-started" or f.get("evidence") or f.get("testedAt")]
    why="harness mới phải not-started, evidence và testedAt trống (đang dùng thì chạy --in-use): "
else:
    badf=[f.get("id","?") for f in fs if f.get("status") not in ("not-started","doing","fail","pass") or (f.get("status")=="pass" and not (f.get("evidence") and f.get("testedAt")))]
    why="status sai, hoặc pass mà thiếu evidence/testedAt: "
nocheck=[f.get("id","?") for f in fs if f.get("story") and not (f.get("description") and f.get("check"))]
if nocheck: badf,why=nocheck,"story thiếu description hoặc check: "
print("BAD "+why+",".join(badf) if badf else "OK %d"%len(fs))
PY
)
  case "$r" in OK*) ok "feature_list.json hợp lệ, ${r#OK } feature hợp lệ";; *) bad "feature_list.json: $r";; esac
else echo "⏭  Không có feature_list.json (bỏ qua nếu không chọn M1)"; fi

# 3. CLAUDE.md trỏ về AGENTS.md
if [ -f CLAUDE.md ]; then
  grep -q '@AGENTS.md' CLAUDE.md && ok "CLAUDE.md có @AGENTS.md" || bad "CLAUDE.md thiếu @AGENTS.md"
fi

# 4. Script dùng set -euo pipefail
for s in init.sh scripts/{check-architecture,benchmark,cleanup-scanner,task,guard-readonly,check-handoff,loop}.sh; do
  [ -f "$s" ] || continue
  grep -q 'set -euo pipefail' "$s" && ok "$s có set -euo pipefail" || bad "$s thiếu set -euo pipefail"
done

# 5. Evaluator không có quyền Edit
if [ -f .claude/agents/evaluator.md ]; then
  grep -E '^tools:' .claude/agents/evaluator.md | grep -q 'Edit' && bad "evaluator.md có quyền Edit" || ok "evaluator.md không có Edit"
fi

# 6. M5: đủ file, agent chỉ-đọc không có Edit/Write, có model và effort
if [ -f docs/WORKFLOW.md ] || [ -f scripts/task.sh ]; then
  for f in docs/WORKFLOW.md scripts/task.sh scripts/story.py scripts/guard-readonly.sh; do
    [ -f "$f" ] && ok "có $f" || bad "thiếu $f (chép từ templates/m5/)"
  done
  for a in planner reproducer implementer reviewer; do
    f=.claude/agents/$a.md
    [ -f "$f" ] || { bad "thiếu $f (chép từ templates/m5/agents/)"; continue; }
    grep -qE '^model: *[^ ]' "$f" && grep -qE '^effort: *(low|medium|high|xhigh|max) *$' "$f" && ok "$f có model và effort" || bad "$f thiếu model hoặc effort (low|medium|high|xhigh|max)"
    case $a in planner|reviewer)
      t=$(grep -E '^tools:' "$f" || true)
      if [ -z "$t" ]; then bad "$f thiếu dòng tools nên có mọi quyền; ghi 'tools: Read, Grep, Glob, Bash'"
      elif echo "$t" | grep -qE 'Edit|Write'; then bad "$f là agent chỉ-đọc nhưng có Edit/Write; ghi 'tools: Read, Grep, Glob, Bash'"
      else ok "$f không có Edit/Write"; fi;; esac
  done
  grep -q 'docs/WORKFLOW.md' AGENTS.md 2>/dev/null && ok "AGENTS.md trỏ tới docs/WORKFLOW.md" || bad "AGENTS.md chưa trỏ tới docs/WORKFLOW.md (dán AGENTS-snippet.md)"
  git check-ignore -q .work/x 2>/dev/null && ok ".work/ đã gitignore" || bad ".work/ chưa gitignore (thêm dòng '.work/' vào .gitignore)"
fi

# 7. M2: biên bản kiểm được
if [ -f session-handoff.md ]; then
  if [ ! -f scripts/check-handoff.sh ]; then bad "thiếu scripts/check-handoff.sh (chép từ templates/m2/)"
  elif out=$(bash scripts/check-handoff.sh); then ok "session-handoff.md đủ mục"
  else bad "session-handoff.md chưa đạt:"; echo "$out"; fi
  grep -q 'check-handoff.sh' AGENTS.md 2>/dev/null && ok "AGENTS.md có luật bàn giao" || bad "AGENTS.md thiếu mục Session Handoff (dán templates/m2/AGENTS-snippet.md)"
fi

# 8. M7: đủ file, có M5
if [ -f docs/LOOP.md ] || [ -f scripts/loop.sh ]; then
  for f in docs/LOOP.md scripts/loop.sh; do [ -f "$f" ] && ok "có $f" || bad "thiếu $f (chép từ templates/m7/)"; done
  [ -f .claude/agents/implementer.md ] && [ -f docs/WORKFLOW.md ] && ok "M7 có M5 đi kèm" || bad "M7 cần M5 (docs/WORKFLOW.md và implementer)"
  grep -q 'docs/LOOP.md' AGENTS.md 2>/dev/null && ok "AGENTS.md trỏ tới docs/LOOP.md" || bad "AGENTS.md chưa trỏ tới docs/LOOP.md (dán templates/m7/AGENTS-snippet.md)"
fi

# 9. M8: đủ file, có M5, cổng được M5 gọi
if [ -f scripts/mobile.mjs ] || [ -f docs/MOBILE.md ] || [ -f mobile.config.json ]; then
  for f in docs/MOBILE.md docs/events.json scripts/mobile.mjs scripts/gates/mobile.sh mobile.config.json e2e/smoke.yaml; do [ -f "$f" ] && ok "có $f" || bad "thiếu $f (chép từ templates/m8/)"; done
  grep -qs 'scripts/gates/' scripts/task.sh && ok "task.sh gọi cổng mobile" || bad "M8 cần M5 bản có scripts/gates (chép lại templates/m5/scripts/task.sh)"
  grep -q 'docs/MOBILE.md' AGENTS.md 2>/dev/null && ok "AGENTS.md trỏ tới docs/MOBILE.md" || bad "AGENTS.md chưa trỏ tới docs/MOBILE.md (dán templates/m8/AGENTS-snippet.md)"
  hits=$(grep -rnIE '\{\{' docs/events.json mobile.config.json e2e/smoke.yaml 2>/dev/null || true)  # thiếu một file thì grep trả 2 dù đã thấy placeholder
  [ -z "$hits" ] && ok "file M8 đã điền" || { bad "Còn placeholder trong file M8:"; echo "$hits"; }
fi

# 10. M9: đủ file, có M8, chặn OTA
if [ -f scripts/release.mjs ] || [ -f docs/RELEASE.md ] || [ -f release.config.json ]; then
  for f in docs/RELEASE.md scripts/release.mjs release.config.json e2e/release/smoke.yaml e2e/release/seed.yaml e2e/release/verify-upgrade.yaml; do [ -f "$f" ] && ok "có $f" || bad "thiếu $f (chép từ templates/m9/)"; done
  [ -f scripts/mobile.mjs ] && ok "M9 có M8 đi kèm" || bad "M9 cần M8 (scripts/mobile.mjs)"
  grep -q 'docs/RELEASE.md' AGENTS.md 2>/dev/null && ok "AGENTS.md trỏ tới docs/RELEASE.md" || bad "AGENTS.md chưa trỏ tới docs/RELEASE.md (dán templates/m9/AGENTS-snippet.md)"
  grep -qs 'eas update' .claude/settings.json && ok "settings chặn eas update" || bad ".claude/settings.json chưa chặn 'eas update' (gộp templates/m9/settings-snippet.json)"
  hits=$(grep -rnIE '\{\{' release.config.json e2e/release store-assets/release-notes.json 2>/dev/null || true)  # thiếu một file thì grep trả 2 dù đã thấy placeholder
  [ -z "$hits" ] && ok "file M9 đã điền" || { bad "Còn placeholder trong file M9:"; echo "$hits"; }
fi

# 11. M10: đủ file, có M8, agent xem lần đầu chỉ đọc được ảnh
if [ -f scripts/design.mjs ] || [ -f docs/DESIGN.md ] || [ -f design.config.json ]; then
  for f in docs/DESIGN.md scripts/design.mjs scripts/gates/design.sh scripts/gates/build/storyboard.sh design.config.json .claude/agents/first-look.md; do [ -f "$f" ] && ok "có $f" || bad "thiếu $f (chép từ templates/m10/)"; done
  grep -qs 'changedApp' scripts/mobile.mjs && ok "M10 có M8 đi kèm" || bad "M10 cần M8 bản có changedApp (chép lại templates/m8/scripts/mobile.mjs)"
  if [ -f .claude/agents/first-look.md ]; then grep -qE '^tools: *Read *$' .claude/agents/first-look.md && ok "first-look chỉ có Read" || bad "first-look.md chỉ được có Read; ghi 'tools: Read'"; fi
  grep -q 'docs/DESIGN.md' AGENTS.md 2>/dev/null && ok "AGENTS.md trỏ tới docs/DESIGN.md" || bad "AGENTS.md chưa trỏ tới docs/DESIGN.md (dán templates/m10/AGENTS-snippet.md)"
fi

# 12. Mốc phiên bản, để update về sau (không bắt buộc)
[ -s .harness-version ] && ok "có .harness-version" || echo "⏭  Chưa có .harness-version (chạy update.py stamp để cập nhật được về sau)"

echo "---"; [ $FAIL -eq 0 ] && echo "PASS" || { echo "FAIL: $FAIL mục"; exit 1; }
