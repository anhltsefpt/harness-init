#!/usr/bin/env bash
# task.sh gọi khi 'check <id> done'. Exit khác 0 = giao diện sai quy chuẩn hoặc chưa được duyệt.
set -euo pipefail
exec node scripts/design.mjs gate "$1"
