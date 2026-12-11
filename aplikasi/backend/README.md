# SmokeMon Backend (PHP + MySQL)

API kecil untuk menyimpan semua riwayat SmokeMon ke MySQL. Aplikasi Flutter
tidak terhubung langsung ke MySQL; semua lewat API ini.

## Isi database `smokemon`

| Tabel           | Isi                                                        |
|-----------------|------------------------------------------------------------|
| `units`         | Daftar unit smoking chamber (awal: `A-04`)                 |
| `settings`      | Pengaturan terakhir yang disimpan (batas suhu/RPM, dll.)   |
| `control_state` | Status kontrol terakhir, dipulihkan saat aplikasi dibuka   |
| `telemetry`     | Rekaman suhu & RPM tiap 5 detik (untuk grafik)             |
| `activity_log`  | Semua aktivitas: kontrol, pengaturan, alarm, sistem        |
| `alarms`        | Kejadian alarm suhu berlebih + kapan disenyapkan/dimatikan |

Semua waktu disimpan dalam UTC.

## Menyiapkan di komputer baru

```sh
mysql -u root < sql/schema.sql
mysql -u root -e "CREATE USER 'smokemon'@'localhost' IDENTIFIED BY 'GANTI_PASSWORD';
  GRANT SELECT, INSERT, UPDATE, DELETE ON smokemon.* TO 'smokemon'@'localhost';"
```

Lalu buat `config.local.php` (lihat contoh di bawah) atau set environment
variable `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASS`.

```php
<?php
return ['db_host' => '127.0.0.1', 'db_port' => 3306, 'db_name' => 'smokemon',
        'db_user' => 'smokemon', 'db_pass' => 'GANTI_PASSWORD'];
```

## Menjalankan

```sh
./start.sh            # http://0.0.0.0:8080
```

Alamat yang dipakai aplikasi:

- Emulator Android: otomatis `http://10.0.2.2:8080`
- macOS / iOS Simulator / web: otomatis `http://localhost:8080`
- HP sungguhan: pakai IP komputer di Wi-Fi yang sama, misalnya
  `flutter run --dart-define=API_URL=http://192.168.1.10:8080`

Jika server mati, aplikasi tetap jalan dan mengantrekan data, lalu mengirimnya
otomatis saat server hidup lagi.

## Catatan keamanan

API ini belum memakai login/kunci API dan memakai HTTP biasa. Cocok untuk
jaringan lokal; jangan dibuka ke internet sebelum ditambah autentikasi & HTTPS.
`config.local.php` berisi password database, jangan dibagikan.
