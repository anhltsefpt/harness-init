#!/usr/bin/env bash
# In một hoặc nhiều section của playbook dưới dạng text thuần.
# Dùng: section.sh <id>...   id: nguyen-tac chon-module m1..m7 cau-hoi nghiem-thu | list
set -euo pipefail
HTML="$(cd "$(dirname "$0")/.." && pwd)/playbook.html"
[ -f "$HTML" ] || { echo "Không thấy $HTML" >&2; exit 2; }
[ $# -ge 1 ] || { echo "Dùng: $0 <id>... (hoặc: list)" >&2; exit 2; }
if [ "$1" = list ]; then grep -o '<section id="[^"]*"' "$HTML" | sed 's/.*id="//;s/"//'; exit 0; fi
for id in "$@"; do
  id=$(echo "$id" | tr 'A-Z' 'a-z')
  out=$(awk -v id="$id" '
    $0 ~ "<section id=\"" id "\"" {on=1}
    on {print}
    on && /<\/section>/ {exit}' "$HTML")
  [ -n "$out" ] || { echo "Không có section: $id" >&2; exit 1; }
  echo "===== $id ====="
  printf '%s\n' "$out" \
    | sed -E 's#</(span|b)>#& #g; s#</(h2|h3|li|tr|p|summary|div)>#&\n#g; s#<button[^>]*>Copy</button>##g; s#<li>#- #g; s#</t[dh]><t[dh][^>]*>#  |  #g' \
    | sed -E 's/<[^>]+>//g; s/&lt;/</g; s/&gt;/>/g; s/&amp;/\&/g' \
    | sed -E '/^[[:space:]]*$/d'
done
