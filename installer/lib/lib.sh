#!/bin/bash

# Rensth installer library
# Shared helpers for install.sh, ui/*.sh and installers/*.sh.
# Inspired by the UX of pterodactyl-installer, written for Rensth.

set -e

# ------------------ Variables ----------------- #

export SCRIPT_RELEASE="${SCRIPT_RELEASE:-v1.0.0}"

export RENSTH_DIR="${RENSTH_DIR:-/var/www/rensth}"
export RENSTH_REPO_URL="${RENSTH_REPO_URL:-https://github.com/justeafp/billing-panel.git}"
export RENSTH_BRANCH="${RENSTH_BRANCH:-main}"
export RENSTH_LANDING_ADDR="${RENSTH_LANDING_ADDR:-127.0.0.1:3100}"

export PHP_BIN="${PHP_BIN:-/usr/bin/php8.4}"
export PHP_SOCKET="${PHP_SOCKET:-/run/php/php8.4-fpm.sock}"
export WEB_USER="www-data"
export WEB_GROUP="www-data"
export RENSTH_LANDING_BIN="/usr/local/bin/rensth-landing"

export PATH="$PATH:/bin:/sbin:/usr/bin:/usr/sbin:/usr/local/bin:/usr/local/sbin"

# OS / architecture (filled by detect_os, executed at the bottom of this file)
export OS=""
export OS_VER=""
export OS_VER_MAJOR=""
export OS_CODENAME=""
export CPU_ARCHITECTURE=""
export ARCH=""
export SUPPORTED=false

# Colors
COLOR_YELLOW=$'\033[1;33m'
COLOR_GREEN=$'\033[0;32m'
COLOR_RED=$'\033[0;31m'
COLOR_NC=$'\033[0m'

email_regex="^[A-Za-z0-9_+-]+(\.[A-Za-z0-9_+-]+)*@([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$"

# --------------------- Lib -------------------- #

lib_loaded() {
  return 0
}

# -------------- Visual functions -------------- #

output() {
  printf '* %s\n' "$1"
}

success() {
  echo ""
  output "${COLOR_GREEN}SUCCESS${COLOR_NC}: $1"
  echo ""
}

error() {
  echo ""
  printf '* %sERROR%s: %s\n' "$COLOR_RED" "$COLOR_NC" "$1" 1>&2
  echo ""
}

warning() {
  echo ""
  output "${COLOR_YELLOW}WARNING${COLOR_NC}: $1"
  echo ""
}

print_brake() {
  local i
  for ((i = 0; i < $1; i++)); do
    echo -n "#"
  done
  echo ""
}

hyperlink() {
  echo -e "\e]8;;${1}\a${1}\e]8;;\a"
}

welcome() {
  print_brake 70
  output "Rensth installer @ $SCRIPT_RELEASE"
  output ""
  output "Panel Laravel (Rensth) + landing page Rust + Wings."
  output ""
  output "Terinspirasi dari pterodactyl-installer. Script ini tidak berafiliasi"
  output "dengan proyek Pterodactyl resmi."
  output ""
  output "Terdeteksi: $OS $OS_VER ($CPU_ARCHITECTURE)"
  print_brake 70
}

# ---------------- System checks --------------- #

require_root() {
  if [[ $EUID -ne 0 ]]; then
    error "Script ini harus dijalankan sebagai root (contoh: sudo bash install.sh)."
    exit 1
  fi
}

require_curl() {
  if ! command -v curl >/dev/null 2>&1; then
    error "curl dibutuhkan untuk menjalankan installer ini."
    output "Install dulu: apt update && apt install -y curl"
    exit 1
  fi
}

check_os_supported() {
  if [ "$SUPPORTED" != true ]; then
    error "OS $OS $OS_VER belum didukung. Didukung: Debian 12/13 dan Ubuntu 22.04/24.04."
    exit 1
  fi
}

check_architecture() {
  if [ "$ARCH" != "amd64" ] && [ "$ARCH" != "arm64" ]; then
    error "Arsitektur $CPU_ARCHITECTURE tidak didukung (hanya x86_64/amd64 dan arm64)."
    exit 1
  fi
}

# ---------------- Package manager ------------- #

update_repos() {
  output "Memperbarui index paket..."
  DEBIAN_FRONTEND=noninteractive apt-get update -y -qq || {
    error "Gagal menjalankan apt-get update."
    return 1
  }
}

install_packages() {
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "$@"
}

# ---------------- Input helpers --------------- #

is_yes() {
  [[ "${1:-}" =~ ^[Yy]([Ee][Ss])?$ ]]
}

is_no() {
  [[ "${1:-}" =~ ^[Nn]([Oo])?$ ]]
}

valid_email() {
  [[ ${#1} -le 191 && "$1" =~ $email_regex ]]
}

is_ip_address() {
  local address="$1" octet
  if [[ "$address" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
    local IFS='.'
    read -r -a octets <<<"$address"
    for octet in "${octets[@]}"; do
      [[ "$octet" =~ ^(0|[1-9][0-9]*)$ ]] || return 1
      ((octet <= 255)) || return 1
    done
    return 0
  fi
  [[ "$address" == *:* && "$address" =~ ^[0-9a-fA-F:]+$ && "$address" != *:::* ]]
}

valid_hostname() {
  if is_ip_address "$1"; then
    return 0
  fi
  [[ ${#1} -le 253 && ! "$1" =~ ^[0-9.]+$ && "$1" =~ ^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)*[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$ ]] || {
    error "Masukkan hostname atau alamat IP yang valid."
    return 1
  }
}

valid_timezone() {
  if [ -d /usr/share/zoneinfo ]; then
    [ -f "/usr/share/zoneinfo/$1" ] || [ -f "/usr/share/zoneinfo/posix/$1" ]
    return
  fi
  [[ "$1" =~ ^[A-Za-z_]+(/[A-Za-z0-9_+-]+)*$ ]]
}

valid_database_identifier() {
  [[ "$1" =~ ^[a-zA-Z0-9_]+$ && ${#1} -le 64 ]] || {
    error "Nama database/username hanya boleh huruf, angka, dan underscore (maksimal 64 karakter)."
    return 1
  }
}

valid_admin_username() {
  [[ "$1" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]{1,189}[a-zA-Z0-9]$ ]] || {
    error "Username 3-191 karakter, diawali/diakhiri huruf atau angka, hanya huruf, angka, titik, dash, underscore."
    return 1
  }
}

valid_admin_password() {
  [[ ${#1} -ge 8 && "$1" =~ [^[:space:]] && ! "$1" =~ [[:cntrl:]] ]] || {
    error "Password minimal 8 karakter dan tidak boleh kosong atau mengandung karakter kontrol."
    return 1
  }
}

valid_database_password() {
  [[ "$1" =~ ^[A-Za-z0-9_.-]{8,64}$ ]] || {
    error "Password database 8-64 karakter dan hanya boleh huruf, angka, titik, dash, underscore."
    return 1
  }
}

required_input() {
  local __resultvar="$1" result=""
  while [ -z "$result" ]; do
    printf '* %s' "$2"
    read -r result || true
    if [ -z "$result" ]; then
      if [ -n "${4:-}" ]; then
        result="$4"
      else
        error "$3"
      fi
    fi
  done
  printf -v "$__resultvar" '%s' "$result"
}

email_input() {
  local __resultvar="$1" result=""
  while ! valid_email "$result"; do
    printf '* %s' "$2"
    read -r result || true
    [ -z "$result" ] && result="${4:-}"
    valid_email "$result" || error "$3"
  done
  printf -v "$__resultvar" '%s' "$result"
}

password_input() {
  local __resultvar="$1" result="" default="${4:-}"
  while [ -z "$result" ]; do
    printf '* %s' "$2"
    IFS= read -r -s result || true
    printf '\n'
    [ -z "$result" ] && result="$default"
    [ -z "$result" ] && error "$3"
  done
  printf -v "$__resultvar" '%s' "$result"
}

confirm_prompt() {
  local prompt="$1" default="${2:-n}" answer hint
  if [ "$default" == "y" ]; then hint="Y/n"; else hint="y/N"; fi
  while true; do
    printf '* %s (%s): ' "$prompt" "$hint"
    read -r answer || true
    answer="${answer:-$default}"
    if is_yes "$answer"; then return 0; fi
    if is_no "$answer"; then return 1; fi
    error "Jawab y atau n."
  done
}

gen_passwd() {
  # Hex string: aman untuk .env, systemd, dan SQL.
  local length="${1:-32}"
  openssl rand -hex $(((length + 1) / 2)) | cut -c1-"$length"
}

detect_public_ip() {
  local ip=""
  ip=$(curl -fsSL --max-time 5 https://api.ipify.org 2>/dev/null || true)
  if ! is_ip_address "$ip"; then
    ip=$(hostname -I 2>/dev/null | awk '{print $1}')
  fi
  echo "${ip:-127.0.0.1}"
}

ask_firewall() {
  CONFIGURE_FIREWALL="${CONFIGURE_FIREWALL:-false}"
  if [ "${RENSTH_UNATTENDED:-false}" == true ]; then
    return 0
  fi
  if confirm_prompt "Konfigurasi UFW (firewall) otomatis?" "n"; then
    CONFIGURE_FIREWALL=true
  fi
}

ask_letsencrypt() {
  CONFIGURE_LETSENCRYPT="${CONFIGURE_LETSENCRYPT:-false}"
  if [ "${RENSTH_UNATTENDED:-false}" == true ]; then
    return 0
  fi
  if confirm_prompt "Konfigurasi HTTPS otomatis dengan Let's Encrypt?" "n"; then
    CONFIGURE_LETSENCRYPT=true
  fi
}

# ---------------- Firewall -------------------- #

install_firewall() {
  if ! command -v ufw >/dev/null 2>&1; then
    update_repos
    install_packages ufw
  fi
  output "Mengaktifkan UFW..."
  ufw allow 22/tcp >/dev/null 2>&1 || true
  ufw --force enable >/dev/null 2>&1 || true
  success "UFW aktif"
}

firewall_allow_ports() {
  local port
  for port in "$@"; do
    ufw allow "$port/tcp" >/dev/null 2>&1 || ufw allow "$port" >/dev/null 2>&1 || true
  done
  ufw --force reload >/dev/null 2>&1 || true
}

# ---------------- Database -------------------- #

mariadb_cli() {
  if command -v mariadb >/dev/null 2>&1; then
    mariadb "$@"
  else
    mysql "$@"
  fi
}

check_database_connection() {
  mariadb_cli -u root -e "SELECT 1;" >/dev/null || {
    error "Tidak bisa terhubung ke MariaDB sebagai root via socket. Pastikan MariaDB berjalan."
    return 1
  }
}

create_db_user() {
  local db_user_name="$1" db_user_password="$2" db_host="${3:-127.0.0.1}"
  output "Membuat user database $db_user_name..."
  mariadb_cli -u root -e "CREATE USER IF NOT EXISTS '$db_user_name'@'$db_host' IDENTIFIED BY '$db_user_password'; ALTER USER '$db_user_name'@'$db_host' IDENTIFIED BY '$db_user_password'; FLUSH PRIVILEGES;"
  success "User database $db_user_name siap"
}

create_db() {
  local db_name="$1" db_user_name="$2" db_host="${3:-127.0.0.1}"
  output "Membuat database $db_name..."
  mariadb_cli -u root -e "CREATE DATABASE IF NOT EXISTS \`$db_name\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci; GRANT ALL PRIVILEGES ON \`$db_name\`.* TO '$db_user_name'@'$db_host'; FLUSH PRIVILEGES;"
  success "Database $db_name siap"
}

# ---------------- File helpers ---------------- #

# render_template <src> <dest> "KEY=value" ...
# Placeholders in the template use {{KEY}} syntax.
render_template() {
  local src="$1" dest="$2" content pair key val
  shift 2
  # Bash 5.2+ treats "&" in the replacement as the matched pattern; disable it.
  shopt -u patsub_replacement 2>/dev/null || true
  content=$(<"$src")
  for pair in "$@"; do
    key="${pair%%=*}"
    val="${pair#*=}"
    content="${content//\{\{${key}\}\}/$val}"
  done
  printf '%s\n' "$content" >"$dest"
}

# env_set <key> <value> [file] — update or append KEY=value in .env safely.
env_set() {
  local key="$1" value="$2" file="${3:-$RENSTH_DIR/.env}"
  "$PHP_BIN" -r '
    [$f, $k, $v] = array_slice($argv, 1);
    $c = file_get_contents($f);
    $pattern = "/^" . preg_quote($k, "/") . "=.*$/m";
    if (preg_match($pattern, $c)) {
        $c = preg_replace_callback($pattern, static fn () => $k . "=" . $v, $c, 1);
    } else {
        $c = rtrim($c, "\n") . "\n" . $k . "=" . $v . "\n";
    }
    file_put_contents($f, $c);
  ' -- "$file" "$key" "$value"
}

# Run a command as the web server user with a writable HOME.
as_web() {
  runuser -u "$WEB_USER" -- env HOME=/tmp PATH="$PATH" "$@"
}

ensure_jq() {
  if ! command -v jq >/dev/null 2>&1; then
    update_repos
    install_packages jq
  fi
}

# Latest stable release tag from a GitHub repository (vX.Y.Z).
latest_release_tag() {
  local repo="$1" tag
  tag=$(curl -fsSL "https://api.github.com/repos/$repo/releases/latest" 2>/dev/null |
    grep -m1 '"tag_name"' | sed -E 's/.*"tag_name": *"([^"]+)".*/\1/')
  [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
  echo "$tag"
}

# ---------------- OS detection --------------- #

detect_os() {
  if [ -f /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    OS=$(echo "${ID:-}" | tr '[:upper:]' '[:lower:]')
    OS_VER="${VERSION_ID:-}"
  else
    OS=$(uname -s | tr '[:upper:]' '[:lower:]')
    OS_VER=""
  fi
  OS_VER_MAJOR="${OS_VER%%.*}"
  OS_CODENAME="${VERSION_CODENAME:-}"
  if [ -z "$OS_CODENAME" ] && command -v lsb_release >/dev/null 2>&1; then
    OS_CODENAME=$(lsb_release -sc)
  fi

  CPU_ARCHITECTURE=$(uname -m)
  case "$CPU_ARCHITECTURE" in
  x86_64) ARCH="amd64" ;;
  arm64 | aarch64) ARCH="arm64" ;;
  *) ARCH="" ;;
  esac

  SUPPORTED=false
  case "$OS" in
  debian)
    [[ "$OS_VER_MAJOR" == "12" || "$OS_VER_MAJOR" == "13" ]] && SUPPORTED=true
    ;;
  ubuntu)
    [[ "$OS_VER_MAJOR" == "22" || "$OS_VER_MAJOR" == "24" ]] && SUPPORTED=true
    ;;
  esac

  export OS OS_VER OS_VER_MAJOR OS_CODENAME CPU_ARCHITECTURE ARCH SUPPORTED
  export DEBIAN_FRONTEND=noninteractive
}

detect_os
