#!/usr/bin/env bash
# YAQUT OS post-connect installer hook (runs from yaqut-setup after Wi-Fi).
# This is intentionally minimal: build and install local YAQUT packages.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DEBIAN_FRONTEND=noninteractive

echo "[yaqut-install] updating package lists..."
sudo apt-get update -y

echo "[yaqut-install] building YAQUT packages..."
bash "$ROOT/scripts/build-debs.sh"

echo "[yaqut-install] installing YAQUT packages..."
sudo apt-get install -y "$ROOT"/dist/packages/yaqut-*.deb

echo "[yaqut-install] applying desktop schema..."
sudo glib-compile-schemas /usr/share/glib-2.0/schemas/ 2>/dev/null || true
sudo update-initramfs -u || true

echo "[yaqut-install] done"
