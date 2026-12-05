#!/usr/bin/env bash
# Smoke test logwatch — jalankan dari root repo: ./tests/smoke.sh
set -uo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/logwatch"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0

ok()   { PASS=$((PASS + 1)); printf 'ok   %s\n' "$1"; }
bad()  { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }
check() { # check <nama> <perintah...>
    local name="$1"; shift
    if "$@" >/dev/null 2>&1; then ok "$name"; else bad "$name"; fi
}

# --- fixture ---------------------------------------------------------------
LOG="$TMP/app.log"
cat > "$LOG" <<'EOF'
2026-12-05 09:00:01 INFO Server started on port 8080
2026-12-05 09:00:02 DEBUG Loading config from /etc/app.conf
2026-12-05 09:00:03 WARN Disk usage at 85%
2026-12-05 09:00:04 ERROR Failed to connect to database: timeout
2026-12-05 09:00:05 INFO Request handled in 12ms
2026-12-05 09:00:06 CRITICAL Out of memory, shutting down
2026-12-05 09:00:07 plain line without any level keyword
2026-12-05 09:00:08 WARNING Retrying connection (attempt 2)
2026-12-05 09:00:09 error lowercase error should still count
2026-12-05 09:00:10 TRACE Entering function handle_request
EOF

run() { "$SCRIPT" --no-follow --color "$@"; }

# --- 1. warna per level -----------------------------------------------------
OUT="$(run --lines 100 "$LOG")"
printf '%s\n' "$OUT" | grep -q $'\033\[1;31m.*ERROR Failed' && ok "error diwarnai merah tebal" || bad "error diwarnai merah tebal"
printf '%s\n' "$OUT" | grep -q $'\033\[1;31m.*CRITICAL' && ok "critical diwarnai merah tebal" || bad "critical diwarnai merah tebal"
printf '%s\n' "$OUT" | grep -q $'\033\[1;33m.*WARN Disk' && ok "warn diwarnai kuning tebal" || bad "warn diwarnai kuning tebal"
printf '%s\n' "$OUT" | grep -q $'\033\[1;33m.*WARNING Retrying' && ok "warning diwarnai kuning tebal" || bad "warning diwarnai kuning tebal"
printf '%s\n' "$OUT" | grep -q $'\033\[2m.*DEBUG Loading' && ok "debug diwarnai redup" || bad "debug diwarnai redup"
printf '%s\n' "$OUT" | grep -q $'\033\[2m.*TRACE Entering' && ok "trace diwarnai redup" || bad "trace diwarnai redup"
printf '%s\n' "$OUT" | grep -q $'\033\[1;31m.*error lowercase' && ok "level lowercase tetap terdeteksi" || bad "level lowercase tetap terdeteksi"
# INFO dan baris tanpa level: tidak ada kode warna di awal baris
INFO_LINE="$(printf '%s\n' "$OUT" | grep 'INFO Server started')"
case "$INFO_LINE" in
    $'\033'*) bad "info tanpa warna" ;;
    *)        ok "info tanpa warna" ;;
esac
PLAIN_LINE="$(printf '%s\n' "$OUT" | grep 'plain line without')"
case "$PLAIN_LINE" in
    *$'\033[1;3'*) bad "baris tanpa level dianggap info (tanpa warna)" ;;
    *)             ok "baris tanpa level dianggap info (tanpa warna)" ;;
esac
# semua baris diakhiri reset saat --color
printf '%s\n' "$OUT" | grep -qv $'\033\[0m$' && bad "setiap baris diakhiri reset" || ok "setiap baris diakhiri reset"

# --- 2. --level -------------------------------------------------------------
OUT="$(run --lines 100 --level error "$LOG")"
[ "$(printf '%s\n' "$OUT" | wc -l)" -eq 3 ] && ok "--level error: 3 baris" || bad "--level error: 3 baris"
printf '%s\n' "$OUT" | grep -q 'ERROR Failed' && ok "--level error: ada ERROR" || bad "--level error: ada ERROR"
printf '%s\n' "$OUT" | grep -q 'CRITICAL' && ok "--level error: ada CRITICAL" || bad "--level error: ada CRITICAL"
printf '%s\n' "$OUT" | grep -q 'error lowercase' && ok "--level error: ada error lowercase" || bad "--level error: ada error lowercase"
printf '%s\n' "$OUT" | grep -q 'WARN Disk' && bad "--level error: WARN tersaring" || ok "--level error: WARN tersaring"
printf '%s\n' "$OUT" | grep -q 'plain line' && bad "--level error: baris tanpa level tersaring" || ok "--level error: baris tanpa level tersaring"

OUT="$(run --lines 100 --level warn "$LOG")"
[ "$(printf '%s\n' "$OUT" | wc -l)" -eq 5 ] && ok "--level warn: 5 baris" || bad "--level warn: 5 baris"
printf '%s\n' "$OUT" | grep -q 'INFO Server' && bad "--level warn: INFO tersaring" || ok "--level warn: INFO tersaring"
printf '%s\n' "$OUT" | grep -q 'DEBUG' && bad "--level warn: DEBUG tersaring" || ok "--level warn: DEBUG tersaring"

OUT="$(run --lines 100 --level warning "$LOG")"
[ "$(printf '%s\n' "$OUT" | wc -l)" -eq 5 ] && ok "--level=warning alias jalan" || bad "--level=warning alias jalan"

OUT="$(run --lines 100 --level fatal "$LOG")"
[ "$(printf '%s\n' "$OUT" | wc -l)" -eq 3 ] && ok "--level=fatal alias jalan" || bad "--level=fatal alias jalan"

# --- 3. --match / --exclude (case-insensitive) ------------------------------
OUT="$(run --lines 100 --match 'database' "$LOG")"
[ "$(printf '%s\n' "$OUT" | wc -l)" -eq 1 ] && ok "--match: 1 baris" || bad "--match: 1 baris"
OUT="$(run --lines 100 --match 'DATABASE' "$LOG")"
[ "$(printf '%s\n' "$OUT" | wc -l)" -eq 1 ] && ok "--match tidak case-sensitive" || bad "--match tidak case-sensitive"
OUT="$(run --lines 100 --exclude 'INFO' "$LOG")"
printf '%s\n' "$OUT" | grep -q 'INFO Server' && bad "--exclude: INFO hilang" || ok "--exclude: INFO hilang"
[ "$(printf '%s\n' "$OUT" | wc -l)" -eq 8 ] && ok "--exclude: 8 baris tersisa" || bad "--exclude: 8 baris tersisa"

# --- 4. --pattern -----------------------------------------------------------
OUT="$(run --lines 100 --pattern 'timeout' --pattern '8080' "$LOG")"
printf '%s\n' "$OUT" | grep -q $'\033\[1;35mtimeout\033\[0m' && ok "--pattern: 'timeout' magenta" || bad "--pattern: 'timeout' magenta"
printf '%s\n' "$OUT" | grep -q $'\033\[1;35m8080\033\[0m' && ok "--pattern kedua: '8080' magenta" || bad "--pattern kedua: '8080' magenta"
OUT="$(run --lines 100 --pattern 'TIMEOUT' "$LOG")"
printf '%s\n' "$OUT" | grep -q $'\033\[1;35mtimeout\033\[0m' && ok "--pattern tidak case-sensitive" || bad "--pattern tidak case-sensitive"
# warna level tetap jalan sesudah sorotan pola (reset lalu warna level lagi)
printf '%s\n' "$OUT" | grep -q $'\033\[1;35mtimeout\033\[0m\033\[1;31m' && ok "warna level dipulihkan sesudah pola" || bad "warna level dipulihkan sesudah pola"

# --- 5. --lines / --no-color ------------------------------------------------
OUT="$(run --lines 2 "$LOG")"
[ "$(printf '%s\n' "$OUT" | wc -l)" -eq 2 ] && ok "--lines 2: 2 baris terakhir" || bad "--lines 2: 2 baris terakhir"
printf '%s\n' "$OUT" | grep -q 'TRACE Entering' && ok "--lines 2: baris terakhir benar" || bad "--lines 2: baris terakhir benar"
OUT="$(run --lines 0 "$LOG")"
[ -z "$OUT" ] && ok "--lines 0: tanpa output" || bad "--lines 0: tanpa output"
OUT="$("$SCRIPT" --no-follow --no-color --lines 100 "$LOG")"
printf '%s\n' "$OUT" | grep -q $'\033' && bad "--no-color: tanpa escape" || ok "--no-color: tanpa escape"

# --- 6. exit code -----------------------------------------------------------
run --lines 100 --match 'tidak-ada-yang-cocok' "$LOG" >/dev/null 2>&1
[ $? -eq 1 ] && ok "exit 1 kalau tidak ada baris tampil" || bad "exit 1 kalau tidak ada baris tampil"
run --lines 100 "$LOG" >/dev/null 2>&1
[ $? -eq 0 ] && ok "exit 0 kalau ada baris tampil" || bad "exit 0 kalau ada baris tampil"
"$SCRIPT" --no-follow "$TMP/hilang.log" >/dev/null 2>&1
[ $? -eq 2 ] && ok "exit 2 file tidak ada" || bad "exit 2 file tidak ada"
"$SCRIPT" --no-follow --level ngawur "$LOG" >/dev/null 2>&1
[ $? -eq 2 ] && ok "exit 2 level tidak dikenal" || bad "exit 2 level tidak dikenal"
"$SCRIPT" --no-follow --lines -1 "$LOG" >/dev/null 2>&1
[ $? -eq 2 ] && ok "exit 2 lines negatif" || bad "exit 2 lines negatif"
"$SCRIPT" --no-follow --opsi-ngawur "$LOG" >/dev/null 2>&1
[ $? -eq 2 ] && ok "exit 2 opsi tidak dikenal" || bad "exit 2 opsi tidak dikenal"
"$SCRIPT" --no-follow --pattern '[invalid(' "$LOG" >/dev/null 2>&1
[ $? -eq 2 ] && ok "exit 2 regex pola tidak valid" || bad "exit 2 regex pola tidak valid"
"$SCRIPT" --no-follow --match '[invalid(' "$LOG" >/dev/null 2>&1
[ $? -eq 2 ] && ok "exit 2 regex match tidak valid" || bad "exit 2 regex match tidak valid"

# --- 7. stdin ----------------------------------------------------------------
OUT="$(printf 'INFO a\nERROR b\n' | "$SCRIPT" --no-follow --color)"
[ "$(printf '%s\n' "$OUT" | wc -l)" -eq 2 ] && ok "stdin: 2 baris" || bad "stdin: 2 baris"
printf '%s\n' "$OUT" | grep -q $'\033\[1;31mERROR b' && ok "stdin: ERROR diwarnai" || bad "stdin: ERROR diwarnai"

# --- 8. beberapa file --------------------------------------------------------
LOG2="$TMP/other.log"
printf 'WARN other file\nINFO other ok\n' > "$LOG2"
OUT="$(run --lines 100 "$LOG" "$LOG2")"
printf '%s\n' "$OUT" | grep -q 'WARN other file' && ok "multi-file: file ke-2 terbaca" || bad "multi-file: file ke-2 terbaca"
printf '%s\n' "$OUT" | grep -q "==> $LOG <==" && ok "multi-file: header tail muncul" || bad "multi-file: header tail muncul"

# --- 9. --help / --version ----------------------------------------------------
check "--help exit 0" "$SCRIPT" --help
check "--version exit 0" "$SCRIPT" --version
"$SCRIPT" --version | grep -q '1.0.0' && ok "--version menampilkan 1.0.0" || bad "--version menampilkan 1.0.0"

# --- 10. mode follow ----------------------------------------------------------
FOLLOW_LOG="$TMP/follow.log"
printf 'INFO start\n' > "$FOLLOW_LOG"
( sleep 0.7; printf 'ERROR boom live\n' >> "$FOLLOW_LOG" ) &
OUT="$(timeout 2 "$SCRIPT" --follow --color --lines 0 "$FOLLOW_LOG" 2>/dev/null || true)"
wait
printf '%s\n' "$OUT" | grep -q $'\033\[1;31m.*ERROR boom live' && ok "follow: baris baru muncul + diwarnai" || bad "follow: baris baru muncul + diwarnai"
printf '%s\n' "$OUT" | grep -q 'INFO start' && bad "follow --lines 0: baris awal tidak tampil" || ok "follow --lines 0: baris awal tidak tampil"

# follow: file yang belum ada saat start, dibuat belakangan.
# Perilaku tail -F: seluruh isi file saat pertama muncul ikut tampil
# (terlepas dari --lines), lalu baris-baris baru sesudahnya juga tampil.
LATE_LOG="$TMP/late.log"
( sleep 0.7; printf 'INFO first line at creation\n' > "$LATE_LOG"
  sleep 0.5; printf 'ERROR appended after creation\n' >> "$LATE_LOG" ) &
OUT="$(timeout 3 "$SCRIPT" --follow --color --lines 0 "$LATE_LOG" 2>/dev/null || true)"
wait
printf '%s\n' "$OUT" | grep -q 'ERROR appended after creation' && ok "follow: file yang dibuat belakangan ikut terbaca" || bad "follow: file yang dibuat belakangan ikut terbaca"
printf '%s\n' "$OUT" | grep -q 'first line at creation' && ok "follow: isi file saat muncul ikut tampil (perilaku tail -F)" || bad "follow: isi file saat muncul ikut tampil (perilaku tail -F)"

# --- ringkasan ---------------------------------------------------------------
printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
