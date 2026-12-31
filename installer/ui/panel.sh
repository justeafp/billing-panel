#!/bin/bash

# Rensth panel installation UI (interactive questions).
# Runs installers/panel.sh in the same shell once confirmed.

set -e -o pipefail

# Load lib if not loaded.
if ! declare -F lib_loaded >/dev/null; then
  if [ -z "${INSTALLER_DIR:-}" ]; then
    INSTALLER_DIR="${RENSTH_INSTALLER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd || echo /tmp/rensth-installer)}"
  fi
  export INSTALLER_DIR
  # shellcheck source=../lib/lib.sh
  source "$INSTALLER_DIR/lib/lib.sh"
fi

require_root
require_curl

# ------------------ Defaults ------------------ #

export FQDN="${FQDN:-}"
export MYSQL_DB="${MYSQL_DB:-rensth}"
export MYSQL_USER="${MYSQL_USER:-rensth}"
export MYSQL_PASSWORD="${MYSQL_PASSWORD:-}"
export timezone="${timezone:-Asia/Jakarta}"
export email="${email:-}"
export user_email="${user_email:-}"
export user_username="${user_username:-admin}"
export user_password="${user_password:-}"
export BUILD_LANDING="${BUILD_LANDING:-true}"
export CONFIGURE_FIREWALL="${CONFIGURE_FIREWALL:-false}"
export CONFIGURE_LETSENCRYPT="${CONFIGURE_LETSENCRYPT:-false}"

UNATTENDED="${RENSTH_UNATTENDED:-false}"

check_existing_install() {
  if [ -f "$RENSTH_DIR/artisan" ] || [ -d "$RENSTH_DIR/.git" ]; then
    error "Instalasi Rensth sudah terdeteksi di $RENSTH_DIR."
    output "Installer ini hanya untuk instalasi baru."
    output "Gunakan menu Uninstall terlebih dahulu, atau update manual (lihat INSTALL.md)."
    exit 1
  fi
}

ask_database() {
  if [ "$UNATTENDED" == true ]; then
    [ -z "$MYSQL_PASSWORD" ] && MYSQL_PASSWORD=$(gen_passwd 32)
    valid_database_identifier "$MYSQL_DB" || { error "Nama database tidak valid"; exit 1; }
    valid_database_identifier "$MYSQL_USER" || { error "Username database tidak valid"; exit 1; }
    valid_database_password "$MYSQL_PASSWORD" || { error "Password database tidak valid"; exit 1; }
    return 0
  fi

  output "Konfigurasi database."
  output "Kamu tidak perlu membuat database sebelumnya, installer akan membuatnya."
  output ""

  while true; do
    required_input MYSQL_DB "Nama database (rensth): " "Nama database tidak boleh kosong" "rensth"
    valid_database_identifier "$MYSQL_DB" && break
  done

  while true; do
    required_input MYSQL_USER "Username database (rensth): " "Username database tidak boleh kosong" "rensth"
    valid_database_identifier "$MYSQL_USER" && break
  done

  local rand_pw
  rand_pw=$(gen_passwd 32)
  while true; do
    password_input MYSQL_PASSWORD "Password database (kosongkan untuk generate otomatis): " "Password database tidak boleh kosong" "$rand_pw"
    valid_database_password "$MYSQL_PASSWORD" && break
  done
}

ask_timezone() {
  if [ "$UNATTENDED" == true ]; then
    valid_timezone "$timezone" || timezone="UTC"
    return 0
  fi

  output "Daftar timezone valid: $(hyperlink 'https://www.php.net/manual/en/timezones.php')"
  while true; do
    printf '* Timezone [Asia/Jakarta]: '
    read -r tz_input || true
    tz_input="${tz_input:-Asia/Jakarta}"
    if valid_timezone "$tz_input"; then
      timezone="$tz_input"
      break
    fi
    error "Timezone tidak valid. Coba lagi."
  done
}

ask_admin() {
  local default_email
  if [ -n "$FQDN" ] && [ "$FQDN" != "localhost" ] && ! is_ip_address "$FQDN"; then
    default_email="admin@$FQDN"
  else
    default_email="admin@example.com"
  fi

  if [ "$UNATTENDED" == true ]; then
    [ -z "$user_email" ] && user_email="$default_email"
    [ -z "$user_password" ] && user_password=$(gen_passwd 16)
    [ -z "$email" ] && email="$user_email"
    valid_email "$user_email" || { error "Email admin tidak valid"; exit 1; }
    valid_admin_username "$user_username" || { error "Username admin tidak valid"; exit 1; }
    valid_admin_password "$user_password" || { error "Password admin tidak valid"; exit 1; }
    return 0
  fi

  output "Akun admin awal."
  while true; do
    email_input user_email "Email admin [$default_email]: " "Email tidak valid" "$default_email"
    valid_email "$user_email" && break
  done
  while true; do
    required_input user_username "Username admin (admin): " "Username tidak boleh kosong" "admin"
    valid_admin_username "$user_username" && break
  done
  while true; do
    password_input user_password "Password admin (minimal 8 karakter): " "Password tidak boleh kosong"
    valid_admin_password "$user_password" && break
  done
  [ -z "$email" ] && email="$user_email"
}

ask_fqdn() {
  local default_fqdn
  default_fqdn=$(detect_public_ip)

  if [ "$UNATTENDED" == true ]; then
    [ -z "$FQDN" ] && FQDN="$default_fqdn"
    valid_hostname "$FQDN" || { error "FQDN tidak valid"; exit 1; }
    return 0
  fi

  while true; do
    printf '* Domain/IP panel (%s): ' "$default_fqdn"
    read -r fqdn_input || true
    fqdn_input="${fqdn_input:-$default_fqdn}"
    if valid_hostname "$fqdn_input"; then
      FQDN="$fqdn_input"
      break
    fi
  done
  FQDN="${FQDN%.}"
}

ask_landing() {
  if [ "$UNATTENDED" == true ]; then
    return 0
  fi
  if confirm_prompt "Build dan pasang landing page Rust (butuh Cargo, ~3-4 menit)?" "y"; then
    BUILD_LANDING=true
  else
    BUILD_LANDING=false
  fi
}

check_fqdn_ssl() {
  SSL_AVAILABLE=false
  if ! is_ip_address "$FQDN" && [ "$FQDN" != "localhost" ]; then
    SSL_AVAILABLE=true
  fi
}

summary() {
  local app_url="http://$FQDN"
  [ "$CONFIGURE_LETSENCRYPT" == true ] && app_url="https://$FQDN"

  print_brake 70
  output "Instalasi panel Rensth"
  output "Lokasi          : $RENSTH_DIR"
  output "URL panel       : $app_url"
  output "Database        : $MYSQL_DB (user: $MYSQL_USER)"
  output "Password DB     : (disembunyikan)"
  output "Timezone         : $timezone"
  output "Admin email     : $user_email"
  output "Admin username  : $user_username"
  output "Admin password   : (disembunyikan)"
  if [ "$UNATTENDED" == true ]; then
    output "  [unattended] DB password    : $MYSQL_PASSWORD"
    output "  [unattended] Admin password : $user_password"
  fi
  output "Landing Rust    : $BUILD_LANDING (port $RENSTH_LANDING_ADDR)"
  output "UFW firewall     : $CONFIGURE_FIREWALL"
  output "Let's Encrypt   : $CONFIGURE_LETSENCRYPT"
  print_brake 70
}

main() {
  check_existing_install
  welcome
  check_os_supported
  check_architecture

  ask_database
  ask_timezone
  ask_fqdn
  ask_admin
  ask_landing

  check_fqdn_ssl

  if [ "$UNATTENDED" != true ]; then
    ask_firewall
    if [ "$SSL_AVAILABLE" == true ]; then
      ask_letsencrypt
    fi
  fi
  if [ "$SSL_AVAILABLE" != true ] && [ "$CONFIGURE_LETSENCRYPT" == true ]; then
    warning "Let's Encrypt tidak tersedia untuk IP/localhost; konfigurasi HTTPS dilewati."
    CONFIGURE_LETSENCRYPT=false
  fi

  summary

  if [ "$UNATTENDED" != true ]; then
    local confirm
    printf '* Lanjutkan instalasi? (y/N): '
    read -r confirm || true
    if ! is_yes "$confirm"; then
      error "Instalasi dibatalkan."
      exit 1
    fi
  fi

  # Run the actual installer in a child shell, keeping exported variables.
  bash -e -o pipefail "$INSTALLER_DIR/installers/panel.sh"
}

main
