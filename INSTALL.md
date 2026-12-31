# Panduan Instalasi Rensth

Panduan lengkap untuk memasang panel **Rensth** (Laravel + React) beserta **landing page** (Rust/axum), **Wings** (daemon node), Nginx, MariaDB/MySQL, dan Redis dari nol.

> Cari perintah tertentu? Lihat [Daftar isi](#daftar-isi) atau bagian [Troubleshooting](#troubleshooting).

> **Mau cepat?** Ada installer otomatis (bergaya pterodactyl-installer) yang melakukan semua langkah di bawah ini. Jalankan sebagai root:

```bash
bash <(curl -s https://raw.githubusercontent.com/justeafp/billing-panel/main/install.sh)
```

> Pilih menu: install panel, install Wings, install panel + Wings di mesin yang sama, atau uninstall. Installer tersedia di folder `installer/` dan `install.sh`; contoh mode unattended ada di [README.md](README.md#-instalasi-auto-installer). Panduan manual di bawah tetap berlaku jika ingin mengatur semuanya sendiri.

---

## Daftar isi

- [Kebutuhan sistem](#kebutuhan-sistem)
- [1. Ambil source code](#1-ambil-source-code)
- [2. Database](#2-database)
- [3. Konfigurasi panel (.env)](#3-konfigurasi-panel-env)
- [4. Instal panel (Composer & migrasi)](#4-instal-panel-composer--migrasi)
- [5. Build frontend](#5-build-frontend)
- [6. Permission folder](#6-permission-folder)
- [7. Nginx & PHP-FPM](#7-nginx--php-fpm)
- [8. Landing page (Rust)](#8-landing-page-rust)
- [9. Wings (daemon node)](#9-wings-daemon-node)
- [10. Mengatur panel lewat UI admin](#10-mengatur-panel-lewat-ui-admin)
- [11. Package Web Hosting (Nginx)](#11-package-web-hosting-nginx)
- [12. DDoS Monitor](#12-ddos-monitor)
- [13. Update & pemeliharaan](#13-update--pemeliharaan)
- [Troubleshooting](#troubleshooting)
- [Daftar file penting](#daftar-file-penting)

---

## Kebutuhan sistem

Diuji di **Debian 13 (trixie)** dengan:

| Komponen | Versi minimum | Catatan |
|---|---|---|
| PHP | 8.4 (8.3+ OK) | ekstensi: `bcmath`, `ctype`, `curl`, `dom`, `fileinfo`, `gd`, `intl`, `json`, `mbstring`, `openssl`, `pdo`, `pdo_mysql`, `tokenizer`, `xml`, `zip` |
| Composer | 2.x | |
| Node.js | 20+ (diuji dengan 22) | untuk build React/Vite |
| MariaDB / MySQL | MariaDB 10.11+ (diuji 11.8) atau MySQL 8 | |
| Redis | 6+ (opsional, disarankan) | queue & cache |
| Nginx | 1.24+ | reverse proxy ke landing & PHP-FPM |
| Rust | stable (cargo 1.8x) | hanya untuk build landing page Rust |
| Docker | 24+ | untuk Wings / node panel |
| Wings | v1.13.x | daemon yang menjalankan server game |

Paket dasar Debian/Ubuntu:

```bash
sudo apt update
sudo apt install -y git curl unzip nginx mysql-server redis-server \
  php8.4-cli php8.4-fpm php8.4-mysql php8.4-xml php8.4-mbstring php8.4-curl \
  php8.4-zip php8.4-bcmath php8.4-gd php8.4-intl php8.4-sqlite3
```

> Di paket Debian, nama paket default biasanya `php-mysql`, `php-fpm`, `php-xml`, dst.
> Jika versi PHP di repositori berbeda, sesuaikan angka `8.4` pada nama paket dan pada
> `fastcgi_pass unix:/run/php/php8.4-fpm.sock;` di konfigurasi Nginx.

Composer, Node, Rust (jika belum ada):

```bash
# Composer
curl -sS https://getcomposer.org/installer | php
sudo mv composer.phar /usr/local/bin/composer

# Node.js (via nvm atau paket sistem)
# Rust (rustup)
curl https://sh.rustup.rs -sSf | sh
source "$HOME/.cargo/env"
```

---

## 1. Ambil source code

Semua ada dalam **satu repository**: panel Laravel di root, landing page Rust di folder `landing/` (dulu repo/folder terpisah `/var/www/rensth-landing`). Setelah `git clone`, kamu langsung punya panel + landing sekaligus.

```bash
git clone https://github.com/justeafp/billing-panel.git /var/www/rensth
cd /var/www/rensth
```

Struktur penting:

```
/var/www/rensth
├── app/                  # backend Laravel (panel)
├── config/modules/      # konfigurasi modul (updates, ddos, webhooks, ...)
├── database/            # migrasi & seeder
├── landing/              # landing page Rust/axum (binary: rensth-landing)
│   ├── Cargo.toml
│   └── src/{main.rs,landing.html,ddos.html}
├── public/
├── resources/scripts/   # frontend React/TypeScript
├── routes/
├── .env.example
├── INSTALL.md            # panduan ini
└── CHANGELOG.md
```

---

## 2. Database

Buat database dan user (ganti password!):

```bash
sudo mysql -e "
CREATE DATABASE rensth CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'rensth'@'127.0.0.1' IDENTIFIED BY 'ganti-password-ini';
GRANT ALL PRIVILEGES ON rensth.* TO 'rensth'@'127.0.0.1';
FLUSH PRIVILEGES;
"
```

> User `rensth` dipakai panel dan landing page. Pastikan bisa diakses dari `127.0.0.1`.

---

## 3. Konfigurasi panel (.env)

Salin contoh lalu sesuaikan:

```bash
cp .env.example .env
```

Nilai penting yang harus diatur:

```dotenv
APP_NAME=Rensth
APP_ENV=production
APP_DEBUG=false
APP_URL=http://127.0.0.1          # ganti ke https://domain-kamu
APP_LOCALE=id
APP_TIMEZONE=Asia/Jakarta

DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=rensth
DB_USERNAME=rensth
DB_PASSWORD=ganti-password-ini

CACHE_STORE=file                  # atau redis
SESSION_DRIVER=file              # atau redis
QUEUE_CONNECTION=database        # atau redis

# URL webhook Discord untuk notifikasi update panel (jangan di-commit!)
UPDATE_WEBHOOK_URL=

# Opsional: webhook khusus DDoS (kalau kosong dipakai UPDATE_WEBHOOK_URL)
# DDOS_WEBHOOK_URL=
# DDOS_WEBHOOK_ENABLED=false
```

Generate key:

```bash
sudo -u www-data php artisan key:generate
```

> `.env` sudah masuk `.gitignore`. Jangan pernah commit file ini.

---

## 4. Instal panel (Composer & migrasi)

Jalankan sebagai user web server (`www-data`) agar kepemilikan file benar:

```bash
sudo -u www-data composer install --no-dev --optimize-autoloader
sudo -u www-data php artisan migrate --force --seed
```

Kalau tidak ingin menjalankan semua seeder, jalankan migrasi saja lalu buat akun admin lewat artisan/seeder yang tersedia (`php artisan db:seed --class=...`). Lihat `database/seeders/` untuk daftar seeder.

Cache konfigurasi & route untuk production:

```bash
sudo -u www-data php artisan config:cache
sudo -u www-data php artisan route:cache
sudo -u www-data php artisan view:cache
```

---

## 5. Build frontend

Install dependency dan build aset React/Vite ke `public/build`. Urutan ini sudah terbukti di server Rensth (pnpm + Vite):

```bash
# pnpm (disarankan, repo memakai pnpm-lock.yaml)
sudo -u www-data -H pnpm install --frozen-lockfile
# atau jika memakai npm:
# sudo -u www-data -H npm install

sudo -u www-data -H env HOME=/tmp PATH=/usr/local/bin:/usr/bin:/bin ./node_modules/.bin/vite build
sudo -u www-data chown -R www-data:www-data public/build
```

Jika `pnpm` belum ada: `sudo npm install -g pnpm` (atau `corepack enable`).

> Build memakan waktu ~3–4 menit. Alternatif: `sudo -u www-data -H pnpm build` jika script `build` sudah benar.

---

## 6. Permission folder

```bash
sudo chown -R www-data:www-data /var/www/rensth
sudo find /var/www/rensth -type d -exec chmod 755 {} \;
sudo find /var/www/rensth -type f -exec chmod 644 {} \;
sudo chmod -R 775 /var/www/rensth/storage /var/www/rensth/bootstrap/cache
sudo chmod +x /var/www/rensth/artisan
```

Pastikan symlink storage ada:

```bash
sudo -u www-data php artisan storage:link
```

---

## 7. Nginx & PHP-FPM

Contoh konfigurasi `/etc/nginx/sites-available/rensth.conf` (dipakai di server Rensth):

```nginx
server {
    listen 80;
    listen [::]:80;
    server_name _;

    root /var/www/rensth/public;
    index index.php;

    client_max_body_size 64m;

    # Root selalu landing page Rust. Dashboard panel ada di /dashboard.
    location = / {
        proxy_pass http://127.0.0.1:3100;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_buffering on;
    }

    # Subrequest internal: cek apakah cookie sesi panel masih valid.
    location = /_rensth_auth {
        internal;
        include fastcgi_params;
        fastcgi_pass unix:/run/php/php8.4-fpm.sock;
        fastcgi_param SCRIPT_FILENAME $document_root/index.php;
        fastcgi_param SCRIPT_NAME /index.php;
        fastcgi_param REQUEST_URI /_rensth/auth;
        fastcgi_param QUERY_STRING "";
        fastcgi_param HTTP_PROXY "";
    }

    location @landing {
        proxy_pass http://127.0.0.1:3100;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_buffering on;
    }

    # Halaman grafik DDoS publik (rekapan) juga dilayani landing Rust.
    location = /ddos {
        proxy_pass http://127.0.0.1:3100;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_buffering on;
    }

    # Landing selalu tersedia di /landing.
    location = /landing {
        proxy_pass http://127.0.0.1:3100;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_buffering on;
    }

    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }

    location ~ \.php$ {
        fastcgi_pass unix:/run/php/php8.4-fpm.sock;
        fastcgi_param SCRIPT_FILENAME $realpath_root$fastcgi_script_name;
        include fastcgi_params;
        fastcgi_hide_header X-Powered-By;
    }

    location ~ /\.ht {
        deny all;
    }
}
```

Aktifkan lalu reload:

```bash
sudo ln -sf /etc/nginx/sites-available/rensth.conf /etc/nginx/sites-enabled/rensth.conf
sudo nginx -t && sudo systemctl reload nginx
sudo systemctl enable --now php8.4-fpm
```

> Jika landing belum dipasang, hapus blok `proxy_pass` ke `127.0.0.1:3100` agar `/` dilayani Laravel.
> Blok `location = /_rensth_auth` dipakai landing page untuk memeriksa apakah cookie sesi panel masih valid (`/_rensth/auth`).
> Untuk HTTPS, tambahkan sertifikat (mis. Certbot) lalu sesuaikan `APP_URL`.

---

## 8. Landing page (Rust)

Landing page ada di `landing/` (Rust + axum, binary `rensth-landing`). Kode ini membaca data dari database panel (game, produk, changelog, `ddos_attacks`) dan merender HTML inline (ringan, gzip ~23 KB).

### Build

```bash
cd /var/www/rensth/landing
cargo build --release
```

> Build release dengan LTO memakan waktu ~3–4 menit.

### Deploy binary

```bash
sudo cp /var/www/rensth/landing/target/release/rensth-landing /usr/local/bin/rensth-landing
sudo chmod 755 /usr/local/bin/rensth-landing
```

### Systemd service

`/etc/systemd/system/rensth-landing.service`:

```ini
[Unit]
Description=Rensth Landing Page (Rust/axum)
After=network.target mariadb.service

[Service]
User=www-data
Group=www-data
ExecStart=/usr/local/bin/rensth-landing
Environment=LANDING_ADDR=127.0.0.1:3100
Environment=LANDING_DB_HOST=127.0.0.1
Environment=LANDING_DB_PORT=3306
Environment=LANDING_DB_NAME=rensth
Environment=LANDING_DB_USER=rensth
Environment=LANDING_DB_PASS=ganti-password-ini
Environment=LANDING_CHANGELOG=/var/www/rensth/CHANGELOG.md
Restart=always
RestartSec=2
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
MemoryMax=128M
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
```

Aktifkan:

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now rensth-landing.service
sudo systemctl status rensth-landing.service
```

### Variabel environment landing

| Variabel | Default | Fungsi |
|---|---|---|
| `LANDING_ADDR` | `127.0.0.1:3100` | alamat bind |
| `LANDING_DB_HOST` | `127.0.0.1` | host MySQL |
| `LANDING_DB_PORT` | `3306` | port MySQL |
| `LANDING_DB_NAME` | `rensth` | nama database |
| `LANDING_DB_USER` | `rensth` | user database |
| `LANDING_DB_PASS` | `rensth` | password database |
| `LANDING_CHANGELOG` | `/var/www/rensth/CHANGELOG.md` | path changelog untuk bagian "Update" |

Route yang dilayani binary ini: `/`, `/landing`, `/ddos`, `/health`, `/robots.txt`.

Cek cepat:

```bash
curl -s http://127.0.0.1:3100/health
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1/
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1/ddos
```

---

## 9. Wings (daemon node)

Wings dijalankan di mesin node (bisa mesin yang sama dengan panel untuk testing).

### Instal Wings

Ambil binary dari release resmi lalu pasang sebagai service:

```bash
sudo curl -L -o /usr/local/bin/wings \
  https://github.com/pterodactyl/wings/releases/download/v1.13.6/wings_linux_amd64
sudo chmod +x /usr/local/bin/wings
wings --version
```

### Buat node di panel

1. Login admin → **Admin → Nodes → Create Node**.
2. Isi tanda isi:
   - **FQDN**: domain/IP node, mis. `127.0.0.1` untuk testing lokal
   - **Use SSL**: mati untuk testing (`http`), nyalakan untuk production
   - **Daemon Server Port**: `8080`
   - **Daemon SFTP Port**: `2022`
   - **Total Memory**: mis. `3072` MB, **Total Disk**: `20000` MB
   - **Deployable**: aktif
3. Buat **Allocations** (port) pada node di tab **Allocations**, misalnya `0.0.0.0:25565` dst.
   > Untuk testing lokal, isi IP allocation `0.0.0.0` dengan alias `127.0.0.1` agar port bisa diakses dari localhost.

> Catatan: di beberapa versi, `php artisan p:node:make` gagal dengan
> `SQLSTATE[42S22]: Column not found: 1054 Unknown column 'daemonListen'`.
> Jika terjadi, buat node lewat UI admin atau lewat script PHP yang memanggil
> `Everest\Services\Nodes\NodeCreationService`.

### Ambil file konfigurasi Wings

Dari tab **Configuration** pada node, salin konfigurasi YAML ke `/etc/pterodactyl/config.yml` (atau jalankan perintah `wings --config` yang ditampilkan).

```bash
sudo mkdir -p /etc/pterodactyl
sudo nano /etc/pterodactyl/config.yml
```

### Service systemd Wings

`/etc/systemd/system/wings.service`:

```ini
[Unit]
Description=Pterodactyl Wings Daemon
After=docker.service
Requires=docker.service
PartOf=docker.service

[Service]
User=root
WorkingDirectory=/etc/pterodactyl
LimitNOFILE=4096
PIDFile=/run/wings/daemon.pid
ExecStart=/usr/local/bin/wings
Restart=on-failure
StartLimitInterval=180
StartLimitBurst=5
RestartSec=5s

[Install]
WantedBy=multi-user.target
```

Aktifkan:

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now wings.service
sudo systemctl status wings.service
```

Log: `/var/log/pterodactyl/wings.log`.

Wings akan otomatis membuat user sistem `pterodactyl` dan folder data di `/var/lib/pterodactyl`.

### Verifikasi koneksi panel ↔ Wings

Di panel admin, node harus berstatus online/terhubung. Atau cek dari server:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/api/system   # 401 = Wings hidup
```

---

## 10. Mengatur panel lewat UI admin

1. Buka `http://127.0.0.1/` → tombol **Masuk** → login admin.
2. Dashboard panel ada di **`/dashboard`** (root `/` selalu landing page).
3. Menu penting:
   - **Admin → Overview**: statistik panel.
   - **Admin → Nodes**: node Wings, alokasi port, konfigurasi.
   - **Admin → Servers**: daftar server seluruh user.
   - **Admin → Nests / Eggs**: katalog game dan instalasi script.
   - **Admin → Products / Billing**: paket dan harga.
   - **Admin → Updates**: changelog panel (dikirim ke Discord via `php artisan rensth:notify-update`).
   - **Admin → DDoS** (menu baru): kelola DDoS Monitor & webhook realtime.
   - **Admin → Settings → Webhooks**: event webhook panel.

### Login default (jika memakai seeder)
Di lingkungan testing Rensth: user `admin` / email `admin@rensth.local`. **Segera ganti password** setelah instalasi.

---

## 11. Package Web Hosting (Nginx)

Panel menyertakan kategori **Web Hosting** dengan egg **Nginx Website**:

- Image: `rensth/nginx-webhost:alpine` (turunan `nginx:alpine` dengan entrypoint yang menjalankan `$STARTUP` seperti image Pterodactyl/yolks).
- Startup: `sh /home/container/start.sh` — menulis `nginx.conf` dari template, lalu menjalankan Nginx dengan root `public/`.
- Variabel egg: `DOMAIN` (domain utama, tanpa `http://` dan tanpa slash).
- `config_startup`: `{"done":"start worker process"}` (dipakai panel untuk menandai server running).
- `config_stop`: `^SIGTERM`.
- Catatan: jika `skip_scripts` bernilai benar saat membuat server, instalasi awal (file `public/index.html`, `start.sh`, `nginx.conf.template`) tidak dijalankan. Biarkan `skip_scripts` = false untuk pemasangan pertama, atau jalankan ulang install dari menu server (tombol Reinstall).
- Menu **Domain** di sidebar server (khusus server dengan fitur `webhost`) menampilkan:
  - Input domain dan tombol simpan.
  - Tabel DNS A record `@` dan `www` + **TXT verifikasi** `_rensth.<domain>` untuk ditambahkan sendiri di Cloudflare (pilih **DNS only**).
  - Tombol **Cek DNS Sekarang** untuk memeriksa propagasi.

Image Nginx custom dibuat di node:

```bash
mkdir -p /tmp/nginximg
cat > /tmp/nginximg/entrypoint.sh <<'SH'
#!/bin/sh
export TZ=${TZ:-UTC}
cd /home/container || exit 1
PARSED=$(echo "${STARTUP}" | sed -e 's/{{/${/g' -e 's/}}/}/g' | eval echo "$(cat -)")
echo "container@pterodactyl~ ${PARSED}"
exec /bin/sh -c "${PARSED}"
SH
cat > /tmp/nginximg/Dockerfile <<'DOCKER'
FROM nginx:alpine
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
ENTRYPOINT []
CMD ["/bin/sh", "/entrypoint.sh"]
DOCKER
sudo docker build -t rensth/nginx-webhost:alpine /tmp/nginximg
```

> Jika image di-push ke registry publik (mis. GHCR/Docker Hub), ganti `docker_images` egg agar node lain bisa pull otomatis.

---

## 12. DDoS Monitor

Fitur DDoS punya dua bagian:

- **Admin → DDoS** (`/admin/ddos`): catat serangan berjalan/selesai, ringkasan statistik, toggle webhook realtime, URL webhook khusus DDoS, tes webhook, kirim ulang laporan per serangan.
- **Publik `/ddos`**: rekapan ringan dari landing page Rust berisi statistik, grafik 14 hari terakhir (jumlah serangan per hari + garis puncak Gbps), daftar serangan berjalan, dan tabel serangan selesai. Halaman publik **tidak pernah** mengirim webhook.

Migrasi tabel dibuat otomatis saat `php artisan migrate` (`ddos_attacks`).

Konfigurasi webhook:

```dotenv
# .env panel
UPDATE_WEBHOOK_URL=https://discord.com/api/webhooks/...   # webhook update panel (fallback DDoS)
DDOS_WEBHOOK_URL=                                          # opsional, khusus DDoS
DDOS_WEBHOOK_ENABLED=false                                 # default; dapat diubah dari Admin → DDoS
```

Pengaturan realtime & URL khusus DDoS juga tersimpan di tabel `settings` (`modules:ddos:webhook_enabled`, `modules:ddos:webhook_url`) dan bisa diubah dari halaman **Admin → DDoS**.

---

## 13. Update & pemeliharaan

### Update panel dari GitHub

```bash
cd /var/www/rensth
sudo -u www-data git pull origin main
sudo -u www-data composer install --no-dev --optimize-autoloader
sudo -u www-data php artisan migrate --force
sudo -u www-data php artisan config:cache && sudo -u www-data php artisan route:cache
# build ulang frontend jika ada perubahan resources/scripts
sudo -u www-data env HOME=/tmp PATH=/usr/local/bin:/usr/bin:/bin ./node_modules/.bin/vite build
sudo -u www-data chown -R www-data:www-data public/build
```

### Update landing page

```bash
cd /var/www/rensth/landing
~/.cargo/bin/cargo build --release
sudo systemctl stop rensth-landing.service
sudo cp target/release/rensth-landing /usr/local/bin/rensth-landing
sudo systemctl start rensth-landing.service
```

### Kirim changelog ke Discord

Tambahkan entri baru di bagian atas `CHANGELOG.md` (format `## YYYY-MM-DD - Judul`), lalu:

```bash
sudo -u www-data php artisan rensth:notify-update --dry-run   # pratinjau
sudo -u www-data php artisan rensth:notify-update             # kirim ke UPDATE_WEBHOOK_URL
```

### Queue worker (disarankan)

Jika `QUEUE_CONNECTION` bukan `sync`, jalankan worker:

```bash
sudo -u www-data php artisan queue:work --sleep=3 --tries=3
```

Bisa dijadikan systemd service `rensth-queue.service`.

---

## Troubleshooting

| Gejala | Penyebab & solusi |
|---|---|
| `/` menampilkan 502 / error proxy | Landing Rust belum jalan. Cek `systemctl status rensth-landing.service`, cek `LANDING_DB_*` di unit, cek `curl http://127.0.0.1:3100/health`. |
| Landing menampilkan data game/produk kosong | Koneksi database landing gagal. Jalankan `curl http://127.0.0.1:3100/health`, lalu cek log `journalctl -u rensth-landing`. |
| `gh` / git push minta login | Jalankan `gh auth login` lalu `gh auth setup-git` sebagai user yang dipakai menjalankan git. |
| Server game macet di `starting` | Pastikan egg mencetak baris `done` (mis. `start worker process` untuk egg Nginx), atau atur `config_startup` egg. |
| `php artisan p:node:make` error `Unknown column 'daemonListen'` | Buat node lewat UI admin atau via `NodeCreationService`. |
| Wings gagal attach / server langsung exit | Cek `docker logs <uuid>` dan `/var/log/pterodactyl/wings.log`. Untuk image non-Pterodactyl (seperti `nginx:alpine`), pastikan image menjalankan `$STARTUP`. |
| Port server tidak bisa diakses dari localhost | Alokasi dengan IP `127.0.0.1` di Wings dipetakan ke IP interface Docker (mis. `172.18.0.1`). Ubah IP allocation menjadi `0.0.0.0` (alias `127.0.0.1`) jika mau listen semua interface. |
| Halaman blank setelah build | Pastikan `public/build` milik `www-data:www-data` dan sudah di-build ulang. |

---

## Daftar file penting

| Path | Keterangan |
|---|---|
| `app/Http/Controllers/Api/Application/Ddos/DdosController.php` | API admin DDoS Monitor |
| `app/Http/Controllers/Api/Client/Servers/DomainController.php` | API Domain (DNS A + TXT + cek DNS) |
| `app/Services/Ddos/DdosWebhookService.php` | Pengiriman webhook DDoS ke Discord |
| `app/Models/DdosAttack.php` | Model tabel `ddos_attacks` |
| `database/migrations/2026_12_31_000001_create_ddos_attacks_table.php` | Migrasi tabel `ddos_attacks` |
| `config/modules/ddos.php` | Konfigurasi modul DDoS (`DDOS_WEBHOOK_URL`, `DDOS_WEBHOOK_ENABLED`) |
| `config/modules/updates.php` | Webhook update panel (`UPDATE_WEBHOOK_URL`) |
| `resources/scripts/components/admin/general/ddos/DdosContainer.tsx` | UI Admin → DDoS |
| `resources/scripts/components/server/startup/DomainContainer.tsx` | UI halaman Domain (Web Hosting) |
| `landing/src/main.rs` | Landing page Rust/axum (route `/`, `/landing`, `/ddos`, `/health`, `/robots.txt`) |
| `landing/src/landing.html` | Template landing page |
| `landing/src/ddos.html` | Template halaman `/ddos` |
| `CHANGELOG.md` | Daftar update panel (dibaca landing) |
| `/etc/nginx/sites-available/rensth.conf` | Konfigurasi Nginx panel & landing |
| `/etc/pterodactyl/config.yml` | Konfigurasi Wings |
| `/etc/systemd/system/wings.service` | Service Wings |
| `/etc/systemd/system/rensth-landing.service` | Service landing Rust |
| `install.sh` | Auto installer (menu interaktif, gaya pterodactyl-installer) |
| `installer/lib/lib.sh` | Library helper installer (deteksi OS, validasi, database, template, dll) |
| `installer/ui/*.sh` | Pertanyaan interaktif untuk panel, Wings, dan uninstall |
| `installer/installers/*.sh` | Proses instalasi panel, Wings, dan uninstall |
| `installer/configs/*` | Template Nginx, `rensth-landing.service`, `rensth-queue.service`, `wings.service` |
