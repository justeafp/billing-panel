#!/bin/bash

# Rensth uninstaller (non-interactive; driven by ui/uninstall.sh).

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

UNINSTALL_TARGET="${UNINSTALL_TARGET:-panel}"
DROP_DATABASE="${DROP_DATABASE:-false}"
REMOVE_FILES="${REMOVE_FILES:-true}"
MYSQL_DB="${MYSQL_DB:-rensth}"
MYSQL_USER="${MYSQL_USER:-rensth}"

uninstall_panel() {
  output "Menghentikan service panel..."

  systemctl disable --now rensth-landing.service >/dev/null 2>&1 || true
  systemctl disable --now rensth-queue.service >/dev/null 2>&1 || true

  rm -f /etc/systemd/system/rensth-landing.service
  rm -f /etc/systemd/system/rensth-queue.service
  systemctl daemon-reload

  rm -f "$RENSTH_LANDING_BIN"
  rm -f /etc/cron.d/rensth

  if [ -f /etc/nginx/sites-enabled/rensth.conf ]; then
    rm -f /etc/nginx/sites-enabled/rensth.conf
  fi
  rm -f /etc/nginx/sites-available/rensth.conf

  if nginx -t >/dev/null 2>&1; then
    systemctl reload nginx >/dev/null 2>&1 || true
  fi

  if [ "$DROP_DATABASE" == true ]; then
    output "Menghapus database $MYSQL_DB dan user $MYSQL_USER..."
    if check_database_connection; then
      mariadb_cli -u root -e "DROP DATABASE IF EXISTS \`$MYSQL_DB\`; DROP USER IF EXISTS '$MYSQL_USER'@'127.0.0.1'; FLUSH PRIVILEGES;"
      success "Database $MYSQL_DB dihapus"
    else
      warning "Database tidak dihapus karena MariaDB tidak bisa diakses."
    fi
  else
    output "Database $MYSQL_DB tidak dihapus."
  fi

  if [ "$REMOVE_FILES" == true ]; then
    if [ -d "$RENSTH_DIR" ]; then
      output "Menghapus direktori $RENSTH_DIR..."
      rm -rf "$RENSTH_DIR"
      success "Direktori panel dihapus"
    fi
  else
    output "Direktori $RENSTH_DIR dibiarkan (REMOVE_FILES=false)."
  fi

  output "Catatan: paket sistem (php8.4, nginx, mariadb, redis) tidak dihapus, karena mungkin dipakai aplikasi lain."

  success "Panel Rensth berhasil di-uninstall"
}

uninstall_wings() {
  output "Menghentikan service Wings..."
  systemctl disable --now wings.service >/dev/null 2>&1 || true
  rm -f /etc/systemd/system/wings.service
  systemctl daemon-reload
  rm -f /usr/local/bin/wings

  if [ -d /etc/pterodactyl ]; then
    output "Menghapus konfigurasi /etc/pterodactyl..."
    rm -rf /etc/pterodactyl
  fi

  success "Wings berhasil di-uninstall"
  output "Catatan: data server di /var/lib/pterodactyl dan container Docker tidak dihapus otomatis."
  output "Hapus manual jika perlu: rm -rf /var/lib/pterodactyl && docker system prune -a"
}

case "$UNINSTALL_TARGET" in
panel)
  uninstall_panel
  ;;
wings)
  uninstall_wings
  ;;
both)
  uninstall_panel
  uninstall_wings
  ;;
*)
  error "Target uninstall tidak dikenal: $UNINSTALL_TARGET"
  exit 1
  ;;
esac

success "Selesai."
