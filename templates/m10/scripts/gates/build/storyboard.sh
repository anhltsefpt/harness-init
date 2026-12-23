#!/usr/bin/env bash
# task.sh gọi khi 'check <id> build' của task feature. Exit khác 0 = người dùng chưa duyệt storyboard.
set -euo pipefail
exec node scripts/design.mjs start "$1"
