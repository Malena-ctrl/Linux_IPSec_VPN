#!/bin/sh
set -e

SCRIPT_NAME="99-vpn-mtu"
DEST_DIR="/etc/NetworkManager/dispatcher.d"
DEST_PATH="${DEST_DIR}/${SCRIPT_NAME}"

if [ "$(id -u)" -ne 0 ]; then
    echo "Please run as root (e.g., sudo ./install.sh)"
    exit 1
fi

cp "./${SCRIPT_NAME}" "$DEST_PATH"
chmod 755 "$DEST_PATH"
chown root:root "$DEST_PATH"

echo "Installed ${DEST_PATH}."
echo "If your VPN is already connected, apply it immediately with:"
echo "  sudo ip link set dev tun0 mtu 1280"
