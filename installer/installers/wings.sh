#!/bin/bash

# Rensth Wings installer (non-interactive; driven by ui/wings.sh).
# Installs Docker, Wings binary, systemd service, and optionally configures
# Wings automatically with `wings configure`.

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

CONFIGURE_FIREWALL="${CONFIGURE_FIREWALL:-false}"
CONFIGURE_WINGS_AUTO="${CONFIGURE_WINGS_AUTO:-false}"
WINGS_PANEL_URL="${WINGS_PANEL_URL:-http://127.0.0.1}"
WINGS_NODE_ID="${WINGS_NODE_ID:-}"
WINGS_API_KEY="${WINGS_API_KEY:-}"
WINGS_INSECURE="${WINGS_INSECURE:-false}"
WINGS_VERSION="${WINGS_VERSION:-}"

dep_install() {
  output "Menginstal dependency Wings untuk $OS $OS_VER..."

  update_repos

  if [ "$CONFIGURE_FIREWALL" == true ]; then
    install_firewall
    firewall_allow_ports 22 8080 2022
  fi

  install_packages ca-certificates curl gnupg lsb-release jq

  mkdir -p /etc/apt/keyrings
  if [ ! -f /etc/apt/keyrings/docker.gpg ]; then
    curl -fsSL "https://download.docker.com/linux/$OS/gpg" | gpg --dearmor --yes -o /etc/apt/keyrings/docker.gpg
  fi
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/$OS ${OS_CODENAME:-bookworm} stable" \
    >/etc/apt/sources.list.d/docker.list

  update_repos
  install_packages docker-ce docker-ce-cli containerd.io docker-compose-plugin

  systemctl enable --now docker >/dev/null 2>&1 || true
  success "Docker terpasang"
}

download_wings() {
  output "Mengunduh Wings..."
  if [ -z "$WINGS_VERSION" ]; then
    WINGS_VERSION=$(latest_release_tag "pterodactyl/wings" || echo "v1.13.6")
  fi

  mkdir -p /etc/pterodactyl
  curl -fL -o /usr/local/bin/wings \
    "https://github.com/pterodactyl/wings/releases/download/$WINGS_VERSION/wings_linux_$ARCH"
  chmod 755 /usr/local/bin/wings
  success "Wings $WINGS_VERSION terpasang di /usr/local/bin/wings"
}

install_service() {
  render_template "$INSTALLER_DIR/configs/wings.service" /etc/systemd/system/wings.service
  chmod 644 /etc/systemd/system/wings.service
  systemctl daemon-reload
  systemctl enable wings.service >/dev/null 2>&1 || true
  success "Service wings.service terpasang"
}

configure_wings() {
  if [ "$CONFIGURE_WINGS_AUTO" != true ]; then
    return 0
  fi

  local args=(configure --panel-url "$WINGS_PANEL_URL" --token "$WINGS_API_KEY" --node "$WINGS_NODE_ID" --override)
  [ "$WINGS_INSECURE" == true ] && args+=(--allow-insecure)

  output "Mengonfigurasi Wings dari panel $WINGS_PANEL_URL (node $WINGS_NODE_ID)..."
  if /usr/local/bin/wings "${args[@]}"; then
    success "Konfigurasi Wings berhasil ditulis ke /etc/pterodactyl/config.yml"
    systemctl restart wings.service
  else
    warning "Gagal mengonfigurasi Wings otomatis. Salin konfigurasi dari Admin -> Nodes -> Configuration ke /etc/pterodactyl/config.yml lalu jalankan: systemctl start wings"
    return 1
  fi
}

goodbye() {
  print_brake 70
  success "Instalasi Wings selesai!"
  output ""
  if [ -f /etc/pterodactyl/config.yml ]; then
    output "Konfigurasi : /etc/pterodactyl/config.yml"
    output "Service     : systemctl status wings.service"
  else
    output "Langkah berikutnya:"
    output "1. Di panel: Admin -> Nodes -> pilih node -> Configuration, salin YAML."
    output "2. Simpan ke /etc/pterodactyl/config.yml"
    output "3. Jalankan: systemctl enable --now wings.service"
  fi
  output "Log Wings    : /var/log/pterodactyl/wings.log"
  output "Cek daemon   : curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/api/system  (401 = hidup)"
  print_brake 70
}

dep_install
download_wings
install_service
configure_wings || true
goodbye
