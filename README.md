# logwatch

Tail + highlight error/warning di log file secara live, dengan warna —
`tail -F` yang lebih enak dibaca. **Hanya membaca — tidak mengubah file
log apa pun.**

```text
$ logwatch /var/log/syslog
2026-12-05 09:00:01 INFO Server started on port 8080
2026-12-05 09:00:03 WARN Disk usage at 85%                  # kuning tebal
2026-12-05 09:00:04 ERROR Failed to connect: timeout        # merah tebal
2026-12-05 09:00:02 DEBUG Loading config ...                # redup
```

## Install

Tidak ada dependensi di luar tool standar: `bash`, `tail`, `awk` (GNU awk).

```bash
git clone https://github.com/ardi969/logwatch.git
cd logwatch
chmod +x logwatch
./logwatch /var/log/syslog
```

Supaya bisa dipanggil dari mana saja, taruh di PATH, misal:

```bash
sudo cp logwatch /usr/local/bin/
```

## Pakai

```bash
logwatch /var/log/syslog                        # ikuti live (default)
logwatch --no-follow --lines 50 app.log         # 50 baris terakhir, lalu keluar
logwatch --level error app.log                  # hanya ERROR ke atas
logwatch --level warn --pattern 'timeout' app.log
logwatch --match 'database' --exclude 'healthcheck' app.log
tail -f app.log | logwatch --no-follow          # baca dari stdin
logwatch app.log other.log                      # beberapa file sekaligus
```

## Opsi

| Opsi | Arti |
| --- | --- |
| `-f`, `--follow` | Ikuti file secara live (`tail -F`). Ini default. |
| `--no-follow` | Tampilkan isi lalu keluar (seperti `cat` + highlight). |
| `--lines N` | Jumlah baris awal yang ditampilkan (default: 10). Di mode `--no-follow`: N baris terakhir. |
| `--level LEVEL` | Hanya tampilkan baris dengan level >= LEVEL: `debug` < `info` < `warn` < `error` (default: `debug`, tampilkan semua). Alias: `warning`, `fatal`, `critical`. |
| `--pattern REGEX` | Sorot (magenta tebal) teks yang cocok dengan REGEX. Bisa diulang. |
| `--match REGEX` | Hanya tampilkan baris yang cocok dengan REGEX (tidak case-sensitive). |
| `--exclude REGEX` | Sembunyikan baris yang cocok dengan REGEX (tidak case-sensitive). |
| `--color` / `--no-color` | Paksa/matikan warna. Default: warna aktif kalau output terminal. |
| `-h`, `--help` | Bantuan. |
| `--version` | Versi. |

## Warna & level

| Level | Warna |
| --- | --- |
| ERROR / FATAL / CRITICAL | Merah tebal, seluruh baris |
| WARN / WARNING | Kuning tebal, seluruh baris |
| INFO | Tanpa warna |
| DEBUG / TRACE | Redup, seluruh baris |

Level dikenali dari kata di barisnya (tidak case-sensitive, harus kata
utuh — `errors` tidak kehitung ERROR). **Baris tanpa kata level yang
dikenali dianggap INFO** — jadi `--level warn` menyembunyikan baris
tanpa level.

## Catatan perilaku

- **File yang belum ada:** di mode follow, logwatch menunggu sampai file
  dibuat (perilaku `tail -F`). Saat file pertama kali muncul, seluruh
  isinya saat itu ikut tampil, terlepas dari `--lines`. Di mode
  `--no-follow`, file yang tidak ada langsung error.
- **Regex tidak valid** (`--pattern`, `--match`, `--exclude`) langsung
  gagal di awal dengan pesan error, bukan di tengah stream.
- **Exit code:** 0 OK, 1 tidak ada baris yang tampil (hanya mode
  `--no-follow`, misal `--match` tidak ada yang cocok — berguna buat
  cron), 2 salah pakai / file tidak ada / tidak bisa dibaca.

## Test

```bash
./tests/smoke.sh   # 52 asersi: warna, filter, exit code, stdin,
                   # multi-file, mode follow + file yang dibuat belakangan
```

## Lisensi

MIT — lihat [LICENSE](LICENSE).
