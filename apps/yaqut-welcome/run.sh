#!/bin/sh
# Yaqut OS — تشغيل شاشة الترحيب (معاينة تصميم)
set -e
cd "$(dirname "$0")"
exec python3 main.py "$@"
