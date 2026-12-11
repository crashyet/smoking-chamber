#!/bin/sh
# Menjalankan SmokeMon API di port 8080 (bisa diakses HP/emulator di jaringan yang sama).
cd "$(dirname "$0")"
PORT="${PORT:-8080}"
echo "SmokeMon API: http://0.0.0.0:$PORT  (Ctrl+C untuk berhenti)"
exec php -S "0.0.0.0:$PORT" -t public public/index.php
