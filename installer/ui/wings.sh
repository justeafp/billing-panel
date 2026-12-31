#!/bin/bash

# Rensth Wings installation UI.
# Wings is the daemon that runs game servers on a node machine.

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
require_curl

# ------------------ Defaults ------------------ #

export CONFIGURE_FIREWALL="${CONFIGURE_FIREWALL:-false}"
export CONFIGURE_WINGS_AUTO="${CONFIGURE_WINGS_AUTO:-false}"
export WINGS_PANEL_URL="${WINGS_PANEL_URL:-http://127.0.0.1}"
export WINGS_NODE_ID="${WINGS_NODE_ID:-}"
export WINGS_API_KEY="${WINGS_API_KEY:-}"
export WINGS_INSECURE="${WINGS_INSECURE:-false}"

UNATTENDED="${RENSTH_UNATTENDED:-false}"

welcome "wings"

check_os_supported
check_architecture

if [ "$UNATTENDED" != true ]; then
  ask_firewall

  if confirm_prompt "Konfigurasi Wings otomatis sekarang pakai Application API key panel?" "n"; then
    CONFIGURE_WINGS_AUTO=true
    required_input WINGS_PANEL_URL "URL panel [$WINGS_PANEL_URL]: " "URL panel tidak boleh kosong" "$WINGS_PANEL_URL"
    while true; do
      required_input WINGS_NODE_ID "ID Node di panel (lihat Admin -> Nodes, mis. 1): " "ID Node tidak boleh kosong"
      [[ "$WINGS_NODE_ID" =~ ^[0-9]+$ ]] && break
      error "ID Node harus berupa angka."
    done
    password_input WINGS_API_KEY "Application API key (Admin -> API, centang read nodes): " "API key tidak boleh kosong"
    if confirm_prompt "Lewati verifikasi sertifikat SSL panel (--allow-insecure)?" "n"; then
      WINGS_INSECURE=true
    fi
  fi

  print_brake 70
  output "Instalasi Wings"
  output "Docker & Wings binary akan diinstal"
  output "Service: wings.service (daemon port 8080, SFTP 2022)"
  output "UFW firewall  : $CONFIGURE_FIREWALL"
  output "Auto-configure : $CONFIGURE_WINGS_AUTO"
  print_brake 70

  printf '* Lanjutkan instalasi Wings? (y/N): '
  read -r confirm || true
  if ! is_yes "$confirm"; then
    error "Instalasi Wings dibatalkan."
    exit 1
  fi
fi

bash -e -o pipefail "$INSTALLER_DIR/installers/wings.sh"
