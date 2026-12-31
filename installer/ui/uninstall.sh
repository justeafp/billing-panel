#!/bin/bash

# Rensth uninstall UI.
# Lets you remove the panel, Wings, or both.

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

UNATTENDED="${RENSTH_UNATTENDED:-false}"
export UNINSTALL_TARGET="${UNINSTALL_TARGET:-}"
export DROP_DATABASE="${DROP_DATABASE:-false}"
export REMOVE_FILES="${REMOVE_FILES:-true}"
export MYSQL_DB="${MYSQL_DB:-rensth}"
export MYSQL_USER="${MYSQL_USER:-rensth}"

print_brake 70
output "Uninstall Rensth"
output ""
output "PERINGATAN: tindakan ini menghapus file instalasi, service,"
output "konfigurasi Nginx, dan (opsional) database. Tidak bisa dibatalkan."
print_brake 70

if [ "$UNATTENDED" != true ] && [ -z "$UNINSTALL_TARGET" ]; then
  output "Apa yang ingin di-uninstall?"
  output "[0] Panel Rensth"
  output "[1] Wings"
  output "[2] Panel + Wings"
  printf '* Input 0-2: '
  read -r choice || true
  case "$choice" in
  0) UNINSTALL_TARGET="panel" ;;
  1) UNINSTALL_TARGET="wings" ;;
  2) UNINSTALL_TARGET="both" ;;
  *)
    error "Pilihan tidak valid."
    exit 1
    ;;
  esac
fi

if [ "$UNATTENDED" != true ]; then
  if [ "$UNINSTALL_TARGET" != "wings" ]; then
    if confirm_prompt "Hapus juga database panel ($MYSQL_DB)?" "n"; then
      DROP_DATABASE=true
    fi

    if confirm_prompt "Hapus juga folder instalasi $RENSTH_DIR?" "y"; then
      REMOVE_FILES=true
    else
      REMOVE_FILES=false
    fi
  fi

  printf '* Ketik "UNINSTALL" untuk konfirmasi: '
  read -r confirm || true
  if [ "$confirm" != "UNINSTALL" ]; then
    error "Uninstall dibatalkan."
    exit 1
  fi
fi

bash -e -o pipefail "$INSTALLER_DIR/installers/uninstall.sh"
