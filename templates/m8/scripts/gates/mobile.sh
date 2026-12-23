#!/usr/bin/env bash
# task.sh gọi khi 'check <id> done'. Exit khác 0 = chưa đủ bằng chứng app chạy thật.
set -euo pipefail
exec node scripts/mobile.mjs gate "$1"
