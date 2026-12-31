#!/bin/bash

# Rensth panel installer (non-interactive; driven by ui/panel.sh).
# Installs: dependencies, panel source, database, .env, migrations,
# admin user, frontend build, Rust landing page, Nginx, cron and queue worker.

set -e -o pipefail

if ! declare -F lib_loaded >/dev/null; then
  if [ -z "${INSTALLER_DIR:-}" ]; then
    INSTALLER_DIR="${RENSTH_INSTALLER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd || echo /tmp/rensth-installer)}"
  fi
  export INSTALLER_DIR
  # shellcheck source=../lib/lib.sh
  source "$INSTALLER_DIR/lib/lib.sh"
fi

require_root

# ------------------ Variables ------------------ #

FQDN="${FQDN:-localhost}"
MYSQL_DB="${MYSQL_DB:-rensth}"
MYSQL_USER="${MYSQL_USER:-rensth}"
MYSQL_PASSWORD="${MYSQL_PASSWORD:-$(gen_passwd 32)}"
timezone="${timezone:-Asia/Jakarta}"
user_email="${user_email:-admin@example.com}"
email="${email:-$user_email}"
user_username="${user_username:-admin}"
user_password="${user_password:-$(gen_passwd 16)}"
BUILD_LANDING="${BUILD_LANDING:-true}"
CONFIGURE_FIREWALL="${CONFIGURE_FIREWALL:-false}"
CONFIGURE_LETSENCRYPT="${CONFIGURE_LETSENCRYPT:-false}"

FINAL_URL="http://$FQDN"

# ------------------ Dependency steps ------------------ #

setup_php_repo() {
  output "Menambahkan repository PHP 8.4..."
  install_packages ca-certificates curl gnupg lsb-release
  mkdir -p /etc/apt/keyrings

  if [ "$OS" == "ubuntu" ]; then
    install_packages software-properties-common
    add-apt-repository -y ppa:ondrej/php >/dev/null
  else
    curl -fsSL https://packages.sury.org/php/apt.gpg | gpg --dearmor --yes -o /etc/apt/keyrings/php.gpg
    echo "deb [signed-by=/etc/apt/keyrings/php.gpg] https://packages.sury.org/php/ ${OS_CODENAME:-bookworm} main" \
      >/etc/apt/sources.list.d/php.list
  fi
}

install_composer() {
  if command -v composer >/dev/null 2>&1; then
    return 0
  fi
  output "Menginstal Composer..."
  curl -fsSL https://getcomposer.org/installer | "$PHP_BIN" -- --install-dir=/usr/local/bin --filename=composer
  success "Composer terpasang"
}

install_node() {
  local major=0
  if command -v node >/dev/null 2>&1; then
    major=$(node -v | sed -E 's/^v([0-9]+).*/\1/')
  fi

  if [ "${major:-0}" -lt 20 ]; then
    output "Menginstal Node.js 22..."
    curl -fsSL https://deb.nodesource.com/setup_22.x | bash - >/dev/null
    install_packages nodejs
  fi

  if ! command -v node >/dev/null 2>&1; then
    error "Node.js gagal diinstal. Cek koneksi ke deb.nodesource.com lalu jalankan ulang."
    exit 1
  fi

  if ! command -v pnpm >/dev/null 2>&1; then
    output "Menginstal pnpm 9.0.6..."
    if command -v corepack >/dev/null 2>&1; then
      corepack enable >/dev/null 2>&1 || true
      corepack prepare pnpm@9.0.6 --activate >/dev/null 2>&1 || npm install -g pnpm@9.0.6 >/dev/null
    else
      npm install -g pnpm@9.0.6 >/dev/null
    fi
  fi

  if ! command -v pnpm >/dev/null 2>&1; then
    error "pnpm gagal diinstal."
    exit 1
  fi

  success "Node $(node -v) dan pnpm $(pnpm -v) siap"
}

install_rust() {
  if command -v cargo >/dev/null 2>&1; then
    return 0
  fi
  if [ -x /root/.cargo/bin/cargo ]; then
    export PATH="/root/.cargo/bin:$PATH"
    return 0
  fi
  output "Menginstal Rust (rustup)..."
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --no-modify-path >/dev/null
  export PATH="/root/.cargo/bin:$PATH"
  success "Rust terpasang ($(cargo --version))"
}

dep_install() {
  output "Menginstal dependency untuk $OS $OS_VER..."

  update_repos

  if [ "$CONFIGURE_FIREWALL" == true ]; then
    install_firewall
    firewall_allow_ports 22 80 443
  fi

  setup_php_repo
  update_repos

  install_packages \
    php8.4 php8.4-cli php8.4-common php8.4-fpm php8.4-mysql php8.4-xml \
    php8.4-mbstring php8.4-curl php8.4-zip php8.4-bcmath php8.4-gd \
    php8.4-intl php8.4-sqlite3 php8.4-opcache \
    mariadb-server mariadb-client \
    nginx redis-server \
    git curl unzip zip tar cron jq openssl tzdata build-essential

  if [ "$CONFIGURE_LETSENCRYPT" == true ]; then
    install_packages certbot python3-certbot-nginx
  fi

  systemctl enable --now mariadb >/dev/null 2>&1 || systemctl enable --now mysql >/dev/null 2>&1 || true
  systemctl enable --now redis-server >/dev/null 2>&1 || true
  systemctl enable --now php8.4-fpm >/dev/null 2>&1 || true
  systemctl enable --now nginx >/dev/null 2>&1 || true

  install_composer
  install_node

  if [ "$BUILD_LANDING" == true ]; then
    install_rust
  fi

  success "Dependency terpasang"
}

# ------------------ Panel steps ------------------ #

download_panel() {
  if [ -d "$RENSTH_DIR" ] && [ -n "$(ls -A "$RENSTH_DIR" 2>/dev/null)" ]; then
    error "Direktori $RENSTH_DIR sudah ada dan tidak kosong. Installer hanya untuk instalasi baru."
    exit 1
  fi

  output "Mengunduh source code Rensth dari $RENSTH_REPO_URL..."
  git clone --depth 1 --branch "$RENSTH_BRANCH" "$RENSTH_REPO_URL" "$RENSTH_DIR"
  # Folder dimiliki www-data, jadi daftarkan sebagai safe.directory agar
  # git tetap bisa dipakai root maupun www-data untuk update.
  git config --system --add safe.directory "$RENSTH_DIR" 2>/dev/null || true
  success "Source code siap di $RENSTH_DIR"
}

configure_panel() {
  local app_url="http://$FQDN"
  [ "$CONFIGURE_LETSENCRYPT" == true ] && app_url="https://$FQDN"
  [ "$CONFIGURE_LETSENCRYPT" == true ] && FINAL_URL="https://$FQDN"

  cd "$RENSTH_DIR" || exit 1
  cp .env.example .env

  output "Menginstal dependency Composer..."
  COMPOSER_ALLOW_SUPERUSER=1 composer install --no-dev --optimize-autoloader --no-interaction
  success "Dependency Composer terpasang"

  output "Mengonfigurasi .env..."
  "$PHP_BIN" artisan key:generate --force

  "$PHP_BIN" artisan p:environment:setup \
    --author="$email" \
    --url="$app_url" \
    --timezone="$timezone" \
    --cache="redis" \
    --session="redis" \
    --queue="redis" \
    --redis-host="127.0.0.1" \
    --redis-pass="null" \
    --redis-port="6379" \
    --telemetry="false" \
    --settings-ui="true"

  "$PHP_BIN" artisan p:environment:database \
    --host="127.0.0.1" \
    --port="3306" \
    --database="$MYSQL_DB" \
    --username="$MYSQL_USER" \
    --password="$MYSQL_PASSWORD"

  env_set APP_NAME "Rensth"
  env_set APP_ENV "production"
  env_set APP_DEBUG "false"
  env_set APP_LOCALE "id"
  env_set RECAPTCHA_ENABLED "false"
  env_set BILLING_CURRENCY_CODE "idr"
  env_set BILLING_CURRENCY_SYMBOL "Rp"

  "$PHP_BIN" artisan config:clear
  success ".env dikonfigurasi"

  output "Menjalankan migrasi database & seeder..."
  "$PHP_BIN" artisan migrate --force --seed
  success "Migrasi & seeder selesai"

  output "Membuat akun admin awal..."
  "$PHP_BIN" artisan p:user:make \
    --email="$user_email" \
    --username="$user_username" \
    --password="$user_password" \
    --admin=1
  success "Akun admin $user_username dibuat"
}

build_frontend() {
  output "Build frontend React/Vite (bisa 3-4 menit)..."
  chown -R "$WEB_USER:$WEB_GROUP" "$RENSTH_DIR"
  cd "$RENSTH_DIR" || exit 1

  as_web pnpm install --frozen-lockfile

  local node_opts="--max-old-space-size=2048"
  if as_web env NODE_OPTIONS="$node_opts" ./node_modules/.bin/vite build; then
    success "Frontend selesai di-build ke public/build"
    return 0
  fi

  warning "Build standar gagal (kemungkinan RAM kurang). Mencoba config hemat memori (vite.lowmem.config.ts)..."
  as_web env NODE_OPTIONS="$node_opts" ./node_modules/.bin/vite build --config vite.lowmem.config.ts
  success "Frontend selesai di-build ke public/build (low-memory config)"
}

install_landing() {
  if [ "$BUILD_LANDING" != true ]; then
    warning "Landing page Rust dilewati (BUILD_LANDING=false); panel melayani / langsung."
    return 0
  fi

  output "Build landing page Rust (bisa 3-4 menit)..."
  cd "$RENSTH_DIR/landing" || exit 1
  cargo build --release
  install -m 755 target/release/rensth-landing "$RENSTH_LANDING_BIN"
  success "Binary landing terpasang di $RENSTH_LANDING_BIN"

  render_template "$INSTALLER_DIR/configs/rensth-landing.service" /etc/systemd/system/rensth-landing.service \
    "landing_bin=$RENSTH_LANDING_BIN" \
    "landing_addr=$RENSTH_LANDING_ADDR" \
    "db_host=127.0.0.1" \
    "db_port=3306" \
    "db_name=$MYSQL_DB" \
    "db_user=$MYSQL_USER" \
    "db_pass=$MYSQL_PASSWORD" \
    "changelog=$RENSTH_DIR/CHANGELOG.md"
  chmod 644 /etc/systemd/system/rensth-landing.service

  systemctl daemon-reload
  systemctl enable rensth-landing.service >/dev/null 2>&1
  systemctl restart rensth-landing.service

  for _ in $(seq 1 10); do
    if curl -fsS "http://$RENSTH_LANDING_ADDR/health" >/dev/null 2>&1; then
      success "Landing page Rust berjalan di http://$RENSTH_LANDING_ADDR"
      return 0
    fi
    sleep 1
  done

  warning "Landing page belum merespons di http://$RENSTH_LANDING_ADDR/health."
  warning "Cek log: journalctl -u rensth-landing.service -n 50"
}

install_queue() {
  render_template "$INSTALLER_DIR/configs/rensth-queue.service" /etc/systemd/system/rensth-queue.service \
    "php_bin=$PHP_BIN" \
    "web_root=$RENSTH_DIR"
  chmod 644 /etc/systemd/system/rensth-queue.service

  systemctl daemon-reload
  systemctl enable rensth-queue.service >/dev/null 2>&1
  systemctl restart rensth-queue.service
  success "Queue worker (rensth-queue.service) berjalan"
}

configure_nginx() {
  local template="nginx_nolanding.conf"
  [ "$BUILD_LANDING" == true ] && template="nginx.conf"

  output "Mengonfigurasi Nginx..."
  rm -f /etc/nginx/sites-enabled/default
  render_template "$INSTALLER_DIR/configs/$template" /etc/nginx/sites-available/rensth.conf \
    "domain=$FQDN" \
    "web_root=$RENSTH_DIR/public" \
    "php_socket=$PHP_SOCKET" \
    "landing_addr=$RENSTH_LANDING_ADDR"
  chmod 644 /etc/nginx/sites-available/rensth.conf
  ln -sf /etc/nginx/sites-available/rensth.conf /etc/nginx/sites-enabled/rensth.conf

  nginx -t
  systemctl reload nginx
  success "Nginx dikonfigurasi untuk $FQDN"
}

configure_ssl() {
  if [ "$CONFIGURE_LETSENCRYPT" != true ]; then
    return 0
  fi

  output "Mengambil sertifikat Let's Encrypt untuk $FQDN..."
  if certbot --nginx --redirect --no-eff-email --non-interactive --agree-tos --email "$email" -d "$FQDN"; then
    FINAL_URL="https://$FQDN"
    env_set APP_URL "https://$FQDN"
    env_set SESSION_SECURE_COOKIE "true"
    success "HTTPS aktif di https://$FQDN"
  else
    warning "Gagal mendapatkan sertifikat Let's Encrypt; panel tetap memakai http://$FQDN"
    env_set APP_URL "http://$FQDN"
  fi
  "$PHP_BIN" "$RENSTH_DIR/artisan" config:clear >/dev/null 2>&1 || true
}

finalize() {
  output "Set permission & cache..."
  mkdir -p "$RENSTH_DIR/bootstrap/cache" \
    "$RENSTH_DIR/storage/framework/cache/data" \
    "$RENSTH_DIR/storage/framework/sessions" \
    "$RENSTH_DIR/storage/framework/views" \
    "$RENSTH_DIR/storage/logs"
  chown -R "$WEB_USER:$WEB_GROUP" "$RENSTH_DIR"
  chmod -R 775 "$RENSTH_DIR/storage" "$RENSTH_DIR/bootstrap/cache"
  chmod 640 "$RENSTH_DIR/.env"

  cd "$RENSTH_DIR" || exit 1
  as_web "$PHP_BIN" artisan storage:link >/dev/null 2>&1 || true

  as_web "$PHP_BIN" artisan config:cache
  if [ -f "$RENSTH_DIR/bootstrap/cache/config.php" ]; then
    chmod 640 "$RENSTH_DIR/bootstrap/cache/config.php"
  fi
  as_web "$PHP_BIN" artisan view:cache >/dev/null 2>&1 || true

  cat >/etc/cron.d/rensth <<EOF
# Rensth scheduler
* * * * * $WEB_USER $PHP_BIN $RENSTH_DIR/artisan schedule:run >> /dev/null 2>&1
EOF
  chmod 644 /etc/cron.d/rensth
  systemctl enable --now cron >/dev/null 2>&1 || systemctl enable --now crond >/dev/null 2>&1 || true
  success "Permission, cache, dan cron siap"
}

goodbye() {
  print_brake 70
  success "Instalasi Rensth selesai!"
  output ""
  output "Landing page : $FINAL_URL/"
  output "Dashboard    : $FINAL_URL/dashboard"
  output "Halaman DDoS : $FINAL_URL/ddos"
  output "Login admin  : $user_email (username: $user_username)"
  output "Lokasi panel : $RENSTH_DIR"
  output ""
  output "Langkah berikutnya:"
  output "1. Buka dashboard, login, dan selesaikan wizard setup bila muncul."
  output "2. Atur webhook/API key di Admin -> Settings atau .env (UPDATE_WEBHOOK_URL, QRIS_API_KEY, dll)."
  output "3. Tambahkan node di Admin -> Nodes, lalu jalankan menu Install Wings di mesin node."
  output "4. Konfigurasi tambahan (Web Hosting, DDoS Monitor, SSL manual) ada di INSTALL.md."
  print_brake 70
}

# ------------------- Main -------------------- #

dep_install
check_database_connection
download_panel
create_db_user "$MYSQL_USER" "$MYSQL_PASSWORD" "127.0.0.1"
create_db "$MYSQL_DB" "$MYSQL_USER" "127.0.0.1"
configure_panel
build_frontend
install_landing
configure_nginx
configure_ssl
finalize
install_queue
goodbye
