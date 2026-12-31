#!/bin/bash

# Rensth auto installer
# Inspired by pterodactyl-installer.
#
# Pemakaian:
#   bash <(curl -s https://raw.githubusercontent.com/justeafp/billing-panel/main/install.sh)
#   bash install.sh panel|wings|both|uninstall
#
# Unattended (tanpa tanya):
#   RENSTH_UNATTENDED=true bash install.sh panel
#   Variabel yang bisa di-set: FQDN, MYSQL_DB, MYSQL_USER, MYSQL_PASSWORD,
#   timezone, email, user_email, user_username, user_password, BUILD_LANDING,
#   CONFIGURE_FIREWALL, CONFIGURE_LETSENCRYPT, WINGS_PANEL_URL, WINGS_NODE_ID,
#   WINGS_API_KEY, CONFIGURE_WINGS_AUTO, UNINSTALL_TARGET, DROP_DATABASE, dll.

set -e -o pipefail

export RENSTH_REPO="justeafp/billing-panel"
export RENSTH_BRANCH="${RENSTH_BRANCH:-main}"
export GITHUB_BASE_URL="${GITHUB_BASE_URL:-https://raw.githubusercontent.com/${RENSTH_REPO}/${RENSTH_BRANCH}/installer}"
export SCRIPT_RELEASE="v1.0.0"

LOG_PATH="${LOG_PATH:-/var/log/rensth-installer.log}"

usage() {
  cat <<EOF
Rensth installer

Pemakaian:
  $0                    Menu interaktif
  $0 panel              Install panel Rensth
  $0 wings              Install Wings (node)
  $0 both               Install panel + Wings di mesin yang sama
  $0 uninstall          Uninstall panel / Wings

Variabel env untuk mode unattended:
  RENSTH_UNATTENDED=true
  FQDN=panel.example.com MYSQL_DB=rensth MYSQL_USER=rensth MYSQL_PASSWORD=...
  timezone=Asia/Jakarta email=admin@example.com
  user_email=admin@example.com user_username=admin user_password=...
  BUILD_LANDING=true CONFIGURE_FIREWALL=false CONFIGURE_LETSENCRYPT=false
  WINGS_PANEL_URL=http://panel.example.com WINGS_NODE_ID=1 WINGS_API_KEY=...
  CONFIGURE_WINGS_AUTO=true
EOF
}

if [ "${1:-}" == "-h" ] || [ "${1:-}" == "--help" ]; then
  usage
  exit 0
fi

if [[ $EUID -ne 0 ]]; then
  echo "* ERROR: Jalankan installer ini sebagai root (contoh: sudo bash install.sh)." >&2
  exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
  echo "* ERROR: curl dibutuhkan untuk menjalankan installer ini." >&2
  exit 1
fi

# ----- Lokal / siapkan file installer ----- #
INSTALLER_DIR="${RENSTH_INSTALLER_DIR:-}"
if [ -z "$INSTALLER_DIR" ]; then
  SCRIPT_DIR=""
  if [ -n "${BASH_SOURCE[0]:-}" ] && [[ "${BASH_SOURCE[0]}" != /dev/fd/* && "${BASH_SOURCE[0]}" != /proc/* ]]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd || true)"
  fi

  if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/installer/lib/lib.sh" ]; then
    INSTALLER_DIR="$SCRIPT_DIR/installer"
  elif [ -f "./installer/lib/lib.sh" ]; then
    INSTALLER_DIR="$(pwd)/installer"
  else
    INSTALLER_DIR="/tmp/rensth-installer"
    rm -rf "$INSTALLER_DIR"
    mkdir -p "$INSTALLER_DIR"

    FILES=(
      "lib/lib.sh"
      "ui/panel.sh"
      "ui/wings.sh"
      "ui/uninstall.sh"
      "installers/panel.sh"
      "installers/wings.sh"
      "installers/uninstall.sh"
      "configs/nginx.conf"
      "configs/nginx_nolanding.conf"
      "configs/rensth-landing.service"
      "configs/rensth-queue.service"
      "configs/wings.service"
    )

    for f in "${FILES[@]}"; do
      mkdir -p "$INSTALLER_DIR/$(dirname "$f")"
      curl -fsSL -o "$INSTALLER_DIR/$f" "$GITHUB_BASE_URL/$f" || {
        echo "* ERROR: Gagal mengunduh $f dari $GITHUB_BASE_URL/$f" >&2
        exit 1
      }
    done
  fi
fi
export INSTALLER_DIR

# shellcheck source=installer/lib/lib.sh
source "$INSTALLER_DIR/lib/lib.sh"

execute() {
  local action="$1" next="${2:-}"
  mkdir -p "$(dirname "$LOG_PATH")"
  echo -e "\n\n* rensth-installer $(date)\n\n" >>"$LOG_PATH"

  bash -e -o pipefail "$INSTALLER_DIR/ui/$action.sh" 2>&1 | tee -a "$LOG_PATH"

  if [ -n "$next" ]; then
    if [ "${RENSTH_UNATTENDED:-false}" == true ]; then
      execute "$next"
    else
      if confirm_prompt "Instalasi $action selesai. Lanjut install $next?" "y"; then
        execute "$next"
      else
        error "Instalasi $next dibatalkan."
        exit 1
      fi
    fi
  fi
}

case "${1:-}" in
panel)
  execute "panel"
  exit 0
  ;;
wings)
  execute "wings"
  exit 0
  ;;
both)
  execute "panel" "wings"
  exit 0
  ;;
uninstall)
  execute "uninstall"
  exit 0
  ;;
"")
  ;;
*)
  error "Aksi tidak dikenal: $1"
  usage
  exit 1
  ;;
esac

welcome ""

done=false
while [ "$done" == false ]; do
  options=(
    "Install panel Rensth"
    "Install Wings (node)"
    "Install panel + Wings di mesin yang sama"
    "Uninstall panel / Wings"
  )
  actions=(
    "panel"
    "wings"
    "panel;wings"
    "uninstall"
  )

  output "Mau install apa?"
  for i in "${!options[@]}"; do
    output "[$i] ${options[$i]}"
  done

  printf '* Input 0-%d: ' "$((${#actions[@]} - 1))"
  if ! read -r action; then
    error "Input tidak tersedia; keluar."
    exit 1
  fi

  if [ -z "$action" ]; then
    error "Input wajib diisi."
    continue
  fi

  if [[ ! "$action" =~ ^[0-9]+$ ]] || ((action >= ${#actions[@]})); then
    error "Pilihan tidak valid."
    continue
  fi

  done=true
  IFS=";" read -r i1 i2 <<<"${actions[$action]}"
  execute "$i1" "$i2"
done
