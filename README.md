<div align="center">

# Rensth

**Game, bot and application hosting panel.**

Fast, secure and fully customisable. Built on Pterodactyl and the Wings daemon.

<br/>

<img src=".github/assets/screenshots/console.png" alt="Rensth server console" width="90%"/>

</div>

---

## What is Rensth?

Rensth is the hosting panel behind [rensth.ai.id](https://rensth.ai.id). It manages game servers, bots and applications through the Wings daemon, and adds the parts a hosting business needs on top: billing, tickets, theming, two languages and a modernised UI.

Customers pick a plan, choose a location, pay, and their server is deployed automatically. Admins manage users, nodes, products and branding from one admin area.

## 🚀 Instalasi (Auto Installer)

Ada **auto installer** bergaya [pterodactyl-installer](https://github.com/pterodactyl-installer/pterodactyl-installer): satu perintah, menu interaktif, tinggal pilih mau install panel, Wings, keduanya, atau uninstall.

Jalankan sebagai **root** di server baru (**Debian 12/13** atau **Ubuntu 22.04/24.04**):

```bash
bash <(curl -s https://raw.githubusercontent.com/justeafp/billing-panel/main/install.sh)
```

Menu yang tersedia:

| Pilihan | Aksi | Fungsi |
|---|---|---|
| `0` | `panel` | Install panel Rensth saja (termasuk landing page Rust) |
| `1` | `wings` | Install Wings (daemon node) saja |
| `2` | `both` | Install panel + Wings di mesin yang sama |
| `3` | `uninstall` | Uninstall panel, Wings, atau keduanya |

Bisa juga langsung memilih aksi tanpa menu:

```bash
bash <(curl -s https://raw.githubusercontent.com/justeafp/billing-panel/main/install.sh) panel
bash <(curl -s https://raw.githubusercontent.com/justeafp/billing-panel/main/install.sh) wings
bash <(curl -s https://raw.githubusercontent.com/justeafp/billing-panel/main/install.sh) uninstall
```

Yang dilakukan installer **panel**:

- Install dependency: PHP 8.4 (repo Sury untuk Debian / PPA ondrej untuk Ubuntu), MariaDB, Redis, Nginx, Composer, Node.js 22 + pnpm, dan Rust (untuk build landing page).
- Clone repository ke `/var/www/rensth`, membuat database + user, menulis `.env`, generate `APP_KEY`, lalu menjalankan migrasi & seeder.
- Membuat akun admin awal (email, username, password ditanyakan).
- Build frontend React/Vite ke `public/build` (±3–4 menit).
- Build landing page Rust (`rensth-landing`) dan memasang service `rensth-landing.service` di `127.0.0.1:3100`.
- Konfigurasi Nginx (`/` → landing, `/dashboard` → panel, `/ddos` → rekap DDoS), cron scheduler, dan queue worker `rensth-queue.service`.
- Opsional: UFW (port 22, 80, 443) dan HTTPS otomatis dengan Let's Encrypt jika memakai domain.

Yang dilakukan installer **Wings**:

- Install Docker dan binary Wings terbaru ke `/usr/local/bin/wings`.
- Memasang `wings.service`.
- Opsional: konfigurasi otomatis lewat `wings configure` memakai Application API key panel (menu **Admin → API**, centang izin read nodes), atau salin YAML dari **Admin → Nodes → Configuration** ke `/etc/pterodactyl/config.yml`.

Mode tanpa tanya-tanya (unattended) untuk otomasi:

```bash
sudo RENSTH_UNATTENDED=true \
  FQDN=panel.example.com \
  MYSQL_DB=rensth MYSQL_USER=rensth MYSQL_PASSWORD=rahasia-panjang \
  email=admin@example.com user_email=admin@example.com user_username=admin user_password=rahasia-admin \
  bash <(curl -s https://raw.githubusercontent.com/justeafp/billing-panel/main/install.sh) panel
```

Log installer tersimpan di `/var/log/rensth-installer.log`. Panduan manual langkah demi langkah (tanpa installer), Web Hosting, DDoS Monitor, dan troubleshooting ada di [INSTALL.md](INSTALL.md).

## ✨ Highlights

| | |
|---|---|
| 💳 **Built-in billing** | Sell server plans with QRIS, Stripe or PayPal. Servers are created on payment and renewed automatically. |
| 🆓 **Free packages** | Offer free plans alongside paid ones. Users can upgrade whenever they like. |
| 🎨 **On-the-fly theming** | Change accent and component colours from the admin area with a live preview. |
| 🧭 **Panel modes** | **Standard** mode for hosting providers; **Personal** mode for small private setups; **Debug** mode for troubleshooting. |
| 🔐 **Modern authentication** | Passkeys (WebAuthn), TOTP two-factor, and Discord / Google sign-in. |
| 🎫 **Tickets & alerts** | A built-in support ticket system and site-wide alert banners. |
| 🤖 **AI assistant** | Optional AI assistant available from the server console. |
| 🔔 **Webhooks** | Send panel events to a Discord channel. |
| 🌐 **Two languages** | English and Bahasa Indonesia, switchable from the account page, with automatic detection by location. |
| 🛡️ **Resource guard** | Servers that stay above 85% CPU or memory are restarted automatically, with a configurable cooldown. |
| 🧩 **Extensible** | React + TypeScript + Tailwind frontend, Laravel backend. |

## 🧱 Stack

- **Panel** - Laravel (PHP 8.4), MariaDB, Redis, built with Vite.
- **Daemon** - [Wings](https://github.com/pterodactyl/wings) with Docker for game servers and bots.
- **Landing page** - Rust + axum (`landing/`), reads data from the panel database.
- **Frontend** - React, TypeScript, Tailwind CSS.

## 🛠️ Development

Panduan instalasi manual lengkap (tanpa installer), Web Hosting, DDoS Monitor, dan troubleshooting: lihat [INSTALL.md](INSTALL.md).

For development:

```bash
composer install
pnpm install
cp .env.example .env
php artisan key:generate
php artisan migrate --seed
pnpm dev
php artisan serve
```

The Wings daemon needs to be reachable from the panel, and each node has to be configured in **Admin → Nodes**.

## 🌐 Languages

The panel ships with English (`en`) and Bahasa Indonesia (`id`). Users can pick a language under **Account → Language**, or leave it on *Automatic* so it follows their location and browser. Translation files live in `resources/lang` (backend) and `resources/scripts/i18n/locales` (frontend).

## 🛡️ Resource guard

`rensth:resource-guard` runs every minute. When a server's CPU or memory stays above the configured threshold for a number of checks, the server is restarted and put on cooldown. Settings are available in **Admin → Settings → General → Resource Guard**, or via environment variables:

```
RESOURCE_GUARD_ENABLED=true
RESOURCE_GUARD_THRESHOLD=85
RESOURCE_GUARD_CHECKS=2
RESOURCE_GUARD_COOLDOWN=10
```

Run `php artisan rensth:resource-guard --dry-run` to see what would happen without restarting anything.

## 📄 License

See [LICENSE.md](LICENSE.md).
