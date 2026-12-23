#!/usr/bin/env bash
# Phát hiện (không chặn) một agent chỉ-đọc đã sửa repo. Exit 0 = không đổi; 1 = có đổi; 2 = gọi sai.
#   guard-readonly.sh save <id>       trước khi gọi agent
#   guard-readonly.sh verify <id>     sau khi agent xong
# Theo dõi cả repo git: HEAD, nhánh đang mở, index, file tracked và file mới (nội dung, quyền chạy),
# .env* ở mọi cấp (trừ node_modules), và .work/<id>/ của project này.
# KHÔNG thấy: file gitignore khác, nhánh khác, tag, git config, và mọi thứ ngoài repo (DB, server).
# Đừng sửa repo này trong lúc agent chạy, nếu không sẽ báo nhầm.
set -euo pipefail
usage() { sed -n '3,4p' "$0" | sed 's/^# *//' >&2; exit 2; }
[ $# -eq 2 ] || usage
case "$2" in *[!A-Za-z0-9._-]*|.*|"") echo "id '$2' không hợp lệ; dùng đúng id của task" >&2; exit 2;; esac
ID=$2; cd "$(dirname "$0")/.."; W="$(git rev-parse --show-prefix).work/$ID"; cd "$(git rev-parse --show-toplevel)"; HERE=$(pwd)
S="$(git rev-parse --absolute-git-dir)/harness-guard-$ID"
trap 'rm -f "$S.paths" "$S.new"' EXIT
state() {
  echo "HEAD $(git rev-parse --verify -q HEAD || echo 'chưa có commit')"
  echo "nhánh $(git symbolic-ref -q HEAD || echo 'không ở nhánh nào')"
  git diff --cached --raw --no-abbrev | sed 's/^/index /'
  : > "$S.paths"
  { git ls-files -z; git ls-files -z --others --exclude-standard
    git ls-files -z --others --ignored --exclude-standard -- ':(glob)**/.env*' ':(exclude,glob)**/node_modules/**'
    if [ -d "$W" ]; then find "$W" -type f -print0; fi; } |
    while IFS= read -r -d '' f; do
      if [ -L "$f" ]; then printf 'link %s %s\n' "$f" "$(readlink "$f")"
      elif [ -f "$f" ]; then
        if [ -x "$f" ]; then printf 'chạy được %s\n' "$f"; fi
        case "$f" in
          *$'\n'*) printf 'file %q %s\n' "$f" "$(git hash-object --no-filters -- "$f")";;
          *) printf '%s\n' "$f" >> "$S.paths";;
        esac
      elif [ ! -e "$f" ]; then printf 'mất %s\n' "$f"; fi
    done | sort -u
  sort -u -o "$S.paths" "$S.paths"
  sed "s|^|$(printf '%s' "$HERE" | sed 's/[&|\\]/\\&/g')/|" "$S.paths" | git hash-object --no-filters --stdin-paths | paste -d' ' - "$S.paths" | sed 's/^/file /'
}
case "$1" in
  save) state > "$S.new"; mv "$S.new" "$S"; echo "Đã lưu trạng thái cho '$ID'";;
  verify)
    [ -f "$S" ] || { echo "Chưa có trạng thái của '$ID'. Sửa: chạy 'guard-readonly.sh save $ID' trước khi gọi agent" >&2; exit 2; }
    state > "$S.new"
    if DIFF=$(diff "$S" "$S.new"); then rm -f "$S"; echo "PASS: repo không đổi"
    else echo "FAIL: repo đã đổi trong lúc agent chỉ-đọc chạy"; printf '%s\n' "$DIFF" | grep '^[<>]' | sed -n '1,20p'
      echo "   → bỏ kết quả của agent, xem 'git status', khôi phục rồi chạy lại từ 'save'"; exit 1; fi;;
  *) usage;;
esac
