# Changelog

Semua perubahan penting pada panel Rensth dicatat di sini, satu bagian `##` per update.
Entri terbaru ada di paling atas.

Setelah menambah entri baru, kirim daftar update ke Discord dengan:

```bash
php artisan rensth:notify-update
```

Gunakan `--dry-run` untuk melihat payload sebelum dikirim.

## 2027-01-01 - Perbaikan kartu paket "Rekomendasi" di landing page

- Kartu paket **Rekomendasi** di landing page tidak lagi menutupi toggle **Bulanan/Tahunan** dan harga paket lain. Sebelumnya class pill badge `.rec` ikut terpasang di seluruh kartu, sehingga elips merah badge meluber ke seluruh kartu; sekarang kartu memakai modifiernya sendiri (`.plan--rec`) dan gaya pill dibatasi ke `.plan-badges .rec`.

## 2027-01-01 - Auto installer gaya pterodactyl-installer

- **Installer satu baris**: `bash <(curl -s https://raw.githubusercontent.com/justeafp/billing-panel/main/install.sh)` — menu interaktif untuk install panel, install Wings, install keduanya di mesin yang sama, atau uninstall. Diuji end-to-end di container Debian 13 (73 pemeriksaan: unit systemd, nginx, `.env`, permission, panggilan artisan, hingga uninstall).
- **Bisa langsung pilih aksi**: `... install.sh panel`, `wings`, `both`, `uninstall` tanpa lewat menu, dan mode unattended (`RENSTH_UNATTENDED=true` + variabel `FQDN`, `MYSQL_*`, `user_*`, dll) untuk otomasi.
- **Installer panel**: memasang PHP 8.4 (repo Sury untuk Debian / PPA ondrej untuk Ubuntu), MariaDB, Redis, Nginx, Composer, Node 22 + pnpm, clone repo ke `/var/www/rensth`, membuat database & user, mengisi `.env`, migrasi + seeder, membuat admin awal, build frontend (fallback ke `vite.lowmem.config.ts` kalau RAM kurang), build landing Rust + `rensth-landing.service`, `rensth-queue.service`, cron scheduler, dan vhost Nginx (`/` landing, `/_rensth_auth`, `/ddos`).
- **Installer Wings**: memasang Docker CE + binary Wings terbaru, `wings.service`, dan opsi konfigurasi otomatis lewat `wings configure` (URL panel, ID node, Application API key) atau salin YAML manual dari Admin → Nodes.
- **Uninstall**: menghapus service, vhost, cron, binary landing, dan opsional folder instalasi serta database; Wings menghapus binary + `/etc/pterodactyl` tanpa menyentuh data server di `/var/lib/pterodactyl`.
- **README & INSTALL.md**: bagian **Instalasi (Auto Installer)** dengan menu, rincian langkah, contoh unattended, dan catatan `/_rensth_auth` pada contoh Nginx manual.

## 2026-12-31 - Node test aktif, domain Cloudflare, paket 2 GB & 3 GB, dan DDoS Monitor

- **Node test Wings aktif**: Wings v1.13.6 terpasang dan berjalan sebagai layanan `wings.service` di node "Node Test" (FQDN 127.0.0.1, port daemon 8080, SFTP 2022) dengan 10 alokasi port. Panel terhubung ke Wings dan siap dipakai uji coba.
- **Egg Nginx bisa berjalan di Wings**: image `rensth/nginx-webhost:alpine` (turunan `nginx:alpine`) dengan entrypoint yang menjalankan perintah startup panel, dan konfirmasi status running lewat output `start worker process`. Server uji "Test Website" berhasil di-install dan bisa diakses di port 8081.
- **Domain milik sendiri + TXT verifikasi**: halaman **Domain** di sidebar server Nginx sekarang menampilkan tabel record DNS yang perlu ditambahkan sendiri di Cloudflare: A record `@` dan `www`, plus TXT verifikasi kepemilikan (`_rensth.<domain>`), lengkap dengan tombol salin, tombol **Cek DNS Sekarang**, catatan **DNS only** untuk Cloudflare, dan peringatan port.
- **Paket 2 GB dan 3 GB**: paket **Standar 2 GB** (Rp 6.000/bulan) kembali tersedia untuk semua kategori, ditambah paket **Rekomendasi 3 GB** (Rp 9.000/bulan) yang diberi badge "Rekomendasi" agar tidak lag. Landing page menampilkan 4 kartu harga: Starter 1 GB, Standar 2 GB, Rekomendasi 3 GB, Pro 4 GB.
- **DDoS Monitor di admin**: menu baru **DDoS** di admin untuk mencatat serangan berjalan/selesai, melihat ringkasan, mengaktifkan notifikasi webhook realtime ke Discord, mengatur URL webhook khusus DDoS, mengirim tes webhook, dan mengirim ulang laporan per serangan.
- **Halaman publik `/ddos`**: halaman ringan di landing yang menampilkan rekapan serangan DDoS — statistik ringkas, grafik 14 hari terakhir (jumlah serangan per hari dan garis puncak Gbps), daftar serangan yang sedang berjalan, dan tabel serangan selesai. Halaman publik hanya menampilkan rekapan, tidak pernah mengirim webhook.

## 2026-12-31 - Web Hosting Nginx dengan pengaturan domain di sidebar

- **Kategori Web Hosting**: ditambahkan nest "Web Hosting" dengan egg "Nginx Website" (docker `nginx:alpine`) dan tiga paket Starter, Standar, serta Pro dengan logo Nginx.
- **Menu Domain di sidebar server**: khusus server Nginx, sidebar server menampilkan menu **Domain** di bagian Configuration untuk mengatur domain website langsung dari panel (menu Startup biasa disembunyikan untuk server web hosting).
- **Halaman Domain**: berisi input domain utama, tabel panduan DNS A record (`@` dan `www` ke IP server), info port server, pratinjau tautan website, serta pengingat restart. Domain divalidasi dan disimpan ke variabel egg `DOMAIN`.
- **Egg Nginx fleksibel**: startup memakai `start.sh` yang menghasilkan `nginx.conf` dari template berisi `DOMAIN` dan `SERVER_PORT`, lalu menjalankan Nginx dengan root folder `public/`; file `public/index.html` contoh dibuat otomatis saat install.
- **Landing dan toko**: kartu Nginx Website dan filter Web Hosting muncul di landing page, paket Web Hosting ikut tampil di toko dengan logo Nginx.

## 2026-12-31 - Landing page baru, dashboard di /dashboard, dan toko lebih rapi

- **Landing page baru**: halaman publik di `/` dengan hero interaktif, marquee game, statistik server, spesifikasi hardware (AMD Ryzen 9 9900X3D, AMD EPYC 7723, Anti-DDoS Path.net & GCore, NVMe SSD & DDR5, uplink 1–10 Gbps, region Indonesia & Singapura), logo asli tiap game, dan modal detail game berisi daftar harga.
- **Spotlight wildcard**: kartu animasi di landing yang bergantian menampilkan game bolak-balik lengkap dengan logo, kategori, deskripsi, dan harga mulai; bisa diklik untuk membuka detail game.
- **Daftar harga diringkas**: paket dengan harga dan spesifikasi sama untuk banyak kategori digabung menjadi 3 kartu (Starter, Standar, Pro) dengan pill kategori, jadi tidak ada daftar paket berulang.
- **Dashboard pindah ke /dashboard**: `/` selalu menampilkan landing page untuk semua pengunjung; dashboard ada di `/dashboard`, sidebar punya tautan "Landing Page" untuk kembali ke `/`, dan redirect setelah login/logout sudah disesuaikan.
- **Rekomendasi paket**: paket Standar diubah menjadi 3 GB RAM / 7 GB disk seharga Rp 9.000/bulan untuk game server; logika "Paling hemat" memilih paket 3 GB untuk game server dan 2 GB untuk bot.
- **Logo toko muncul**: ikon kategori dan produk di halaman Toko sekarang memakai logo game asli (sebelumnya kotak kosong karena berisi nama ikon FontAwesome).
- **Statistik landing**: angka jumlah game dan kategori kini dirender statis dari server, tidak lagi memakai animasi count-up yang bisa berubah-ubah.
- **Webhook update aman**: URL webhook Discord dipindah dari `config/modules/updates.php` ke `.env` (`UPDATE_WEBHOOK_URL`) sehingga tidak ikut tampil saat kode diunggah ke GitHub.
- **Notifikasi update**: daftar update di panel dan webhook Discord diperbarui dengan seluruh perubahan di atas.

## 2026-12-31 - Rcoin jadi pembayaran utama, pembatalan top-up, dan embed Discord baru

- **Rcoin jadi pembayaran utama** di checkout dan halaman perpanjangan server: tombol Rcoin tampil pertama, QRIS menjadi opsi kedua. Kalau saldo belum cukup, muncul tautan cepat untuk top up.
- **Informasi billing per jam** sekarang tampil jelas di checkout dan halaman perpanjangan: tarif per jam dihitung dari harga paket ÷ 720 jam (÷ 8760 untuk paket tahunan), plus penjelasan bahwa saldo dipakai untuk membuat, menjalankan, dan memperpanjang server.
- **Pembatalan top-up**: top-up Rcoin yang masih menunggu pembayaran bisa dibatalkan dari halaman dompet, lengkap dengan riwayat top-up dan statusnya.
- **Admin → User → Manage** sekarang punya kotak **Rcoin wallet** untuk menambah atau mengurangi saldo secara manual (dengan catatan), dipakai saat gateway pembayaran error atau untuk koreksi saldo.
- **Embed Discord** untuk update dirapikan: judul dengan emoji, satu kolom per perubahan dengan emoji sesuai topik, tautan panel dan changelog, serta footer tanggal.
- Repository GitHub dibuat ulang agar daftar 205 kontributor lama hilang total; riwayat lama tetap tersimpan di repository `billing-panel-backup-20261230`.

## 2026-12-30 - Dompet Rcoin, billing per jam, dan perbaikan checkout

- **Dompet Rcoin**: setiap akun sekarang punya saldo Rcoin yang bisa di-top up lewat QRIS (minimal Rp1.000) di menu **Billing → Rcoin**. Saldo dipakai untuk membuat server baru, memperpanjang, dan membayar tagihan per jam.
- **Billing per jam**: server aktif ditagih tiap jam dari saldo (harga bulanan ÷ 720 jam, jadi paket Rp3.000/bulan = Rp4,17/jam untuk 1 GB). Masa aktif server otomatis diperpanjang selama saldo cukup; kalau saldo habis, server disuspend sampai di-top up. Berlaku untuk semua produk.
- Checkout sekarang punya tombol **Bayar dengan Rcoin** di samping pembayaran QRIS jika saldo mencukupi; kalau belum, muncul tautan cepat ke halaman top up.
- Riwayat saldo menampilkan setiap top up, pembelian, perpanjangan, dan potongan per jam.
- **Perbaikan checkout**: membuat pesanan QRIS tidak lagi gagal dengan "unexpected error" karena variabel halaman pembayaran dipakai sebelum diisi.
- Menu admin sekarang punya kotak pencarian untuk menyaring menu dengan cepat.

## 2026-12-30 - Diskon persen per produk dan perbaikan statistik server

- Form **create/edit produk** di **Admin → Billing → Categories** sekarang punya kolom **Discount (%)** (0-99). Diskon otomatis berlaku ke harga bulanan dan tahunan, dengan pratinjau harga setelah diskon.
- Harga diskon dipakai konsisten di toko, checkout, perpanjangan, upgrade, tagihan server, dan ringkasan admin. Kode diskon tetap bisa ditumpuk di atas diskon produk.
- Toko menampilkan badge `-X%` dan harga asli dicoret; tabel produk admin juga menampilkan harga setelah diskon.
- **Dashboard**: kartu CPU/Memory di daftar server tidak lagi nyangkut di `100%`. Angka yang tampil sekarang adalah pemakaian asli (misalnya `196.6% / 50%` dan `700 MiB / 512 MiB`), sama seperti di halaman konsol server; batang grafiknya tetap penuh saat pemakaian melewati batas paket.

## 2026-12-30 - Perbaikan halaman Orders

- **Billing → Orders** tidak lagi error: dua komponen di halaman itu (kartu ringkasan dan komponen halaman utamanya) memakai fungsi terjemahan tanpa menyiapkannya, yang membuat seluruh halaman gagal dimuat. Keduanya sudah diperbaiki dan halaman sudah diuji langsung di browser headless tanpa error.

## 2026-12-30 - Terjemahan menyeluruh antarmuka

- Label bersama sekarang otomatis diterjemahkan: judul tombol, judul tabel, judul kotak/konten, dialog, dan form (termasuk yang di area admin). Kamu tidak perlu lagi membuka tiap halaman untuk mencari teks Inggris yang tersisa.
- Kamus Bahasa Indonesia ditambah ratusan entri (menu admin, database, cadangan, jadwal, berkas, pengguna, peran, API, webhook, dan pengaturan).
- Riwayat pesanan otomatis diperbarui tiap 30 detik selama ada pesanan yang menunggu pembayaran, jadi status QRIS berubah tanpa memuat ulang halaman.

## 2026-12-30 - Riwayat pesanan, logo Rensth, dan terjemahan tambahan

- **Riwayat pesanan**: pesanan yang belum dibayar sekarang punya tombol **Lanjutkan pembayaran** (membuka lagi halaman QRIS/pembayaran) dan **Batalkan**. Jadi kalau tab pembayaran tidak sengaja tertutup, kamu bisa kembali dari **Billing → Orders**.
- Checkout menyimpan tautan halaman pembayaran di pesanan, dan teks "pembayaran dengan Stripe" diganti menjadi halaman pembayaran yang aman (QRIS atau Stripe sesuai konfigurasi).
- **Dashboard**: memperbaiki teks "Selamat datang kembali, :name" yang muncul mentah. Sekarang nama pengguna benar-benar ditampilkan. Teks "Panel online" yang sebelumnya tampil sebagai kode `t('Panel online')` juga diperbaiki.
- **Logo**: logo Rensth baru dipasang di sidebar, favicon, dan pengaturan panel (menggantikan avatar GitHub lama).
- **ToS/Privacy di menu admin**: kolom URL di **Admin → Billing** sekarang menampilkan nilai yang tersimpan, menerima path internal (`/account/billing/terms`, `/account/billing/privacy`) maupun URL eksternal, dan diberi keterangan.
- Terjemahan Bahasa Indonesia ditambah untuk toko, checkout, ringkasan pesanan, status pesanan, konsol server (grafik, dialog edit/instal ulang, kontrol daya), dashboard, dan navigasi server.

## 2026-12-30 - Dua bahasa, Resource Guard di menu admin, dan perbaikan konsol

- Panel kini mendukung dua bahasa: **English** dan **Bahasa Indonesia**. Bahasa bisa dipilih di **Account → Language**, atau dibiarkan **Otomatis** mengikuti lokasi IP pengunjung (Cloudflare) dan bahasa browser.
- Menambahkan terjemahan backend (`resources/lang/id`) dan frontend (`resources/scripts/i18n`), mencakup menu navigasi, halaman masuk/daftar, dashboard, konsol server, dan checkout.
- Pengaturan **Resource Guard** (aktif, ambang batas, jumlah pemeriksaan, cooldown) sekarang tersedia di **Admin → Settings → General**, tidak hanya lewat environment variable.
- Kartu statistik server diperbesar dan ditata ulang (2 kolom di tablet, 3 di layar lebar) agar tidak mepet; alamat server tetap terblur dan otomatis terseleksi saat diklik.
- Nginx sekarang mem-proxy `/api/system` ke Wings sehingga daftar lokasi muncul di halaman checkout.
- Branding: sisa nama Jexpanel/Jexactyl diganti menjadi Rensth di seluruh repo, termasuk README, nama paket composer/npm, dan workflow.

## 2026-12-30 - Kartu statistik server, sensor alamat, dan resource guard

- Kartu statistik di konsol server (Address, Uptime, CPU Load, Memory, Disk) sekarang benar-benar menampilkan nilainya; sebelumnya teks mengecil sampai tak terlihat karena `useFitText`.
- Alamat server disensor (blur) dan baru terbuka saat diklik.
- Menambahkan kartu **Bandwidth** (↓ rx · ↑ tx) di samping CPU, RAM, dan Disk.
- **Resource guard**: command `rensth:resource-guard` berjalan tiap menit. Server yang CPU atau RAM-nya melewati 85% limit selama 2 pemeriksaan berturut-turut otomatis di-restart, dengan cooldown 10 menit agar tidak restart berulang. Di bawah 85% tidak ada tindakan.
- Ambang batas bisa diatur lewat `RESOURCE_GUARD_ENABLED`, `RESOURCE_GUARD_THRESHOLD`, `RESOURCE_GUARD_CHECKS`, dan `RESOURCE_GUARD_COOLDOWN` (`config/modules/guard.php`).

## 2026-12-30 - Halaman Updates di panel

- Menambahkan halaman **Updates** di admin (`/admin/updates`) yang menampilkan daftar update dari `CHANGELOG.md`.
- Endpoint baru `GET /api/application/updates` beserta `ChangelogService` yang dipakai bersama oleh halaman dan command notifikasi.
- `rensth:notify-update` sekarang memakai parser yang sama dengan halaman Updates.

## 2026-12-30 - Rebuild UI, halaman legal, dan notifikasi update

- Rebuild frontend dari sumber dengan konfigurasi hemat memori, bukan menambal aset minified.
- Desain sistem baru: font Inter/Sora, permukaan glass, hairline border, dan aksen crimson `#dc2626` yang tetap mengikuti pengaturan tema admin.
- Halaman login/daftar/reset password didesain ulang menjadi layout dua kolom dengan panel brand Rensth.
- Dashboard dirapikan: sapaan pengguna, indikator panel online, jumlah server dari total pagination, dan kartu server yang lebih bersih.
- Perbaikan status dashboard: titik status server offline sekarang punya warna, dan persentase memori tidak lagi rusak saat limit server unlimited.
- Menambahkan halaman **Terms of Service** dan **Privacy Policy** di `/account/billing/terms` dan `/account/billing/privacy`.
- Teks legal di halaman billing dan checkout sekarang menuju halaman tersebut lewat `LegalLink` (navigasi internal tanpa reload halaman).
- Branding Rensth: favicon baru (tile merah dengan huruf R), manifest, pinned tab, dan penggantian sisa teks Jexactyl/Pterodactyl di UI.
- Menambahkan command `rensth:notify-update` untuk mengirim daftar update terbaru ke Discord melalui webhook.
