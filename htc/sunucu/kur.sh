#!/usr/bin/env bash
# HTC Uzak Destek sunucusunu temiz bir Ubuntu 22.04 / 24.04 VPS'e kurar.
# Kullanım (root):  bash kur.sh destek.htcyazilim.com
# Tekrar çalıştırılabilir; var olan anahtarı (data/id_ed25519) korur.
set -euo pipefail

SUNUCU="${1:-}"
if [ -z "$SUNUCU" ]; then
  echo "Kullanım: bash kur.sh <sunucu-adı-veya-IP>   (ör. destek.htcyazilim.com)" >&2
  exit 1
fi
if [ "$(id -u)" -ne 0 ]; then
  echo "root olarak çalıştırın (sudo bash kur.sh ...)" >&2
  exit 1
fi

HEDEF=/opt/htc-destek
BURASI="$(cd "$(dirname "$0")" && pwd)"

echo "==> Docker"
if ! command -v docker >/dev/null 2>&1; then
  apt-get update
  apt-get install -y ca-certificates curl
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  . /etc/os-release
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
fi

echo "==> Güvenlik duvarı (ufw)"
if ! command -v ufw >/dev/null 2>&1; then apt-get install -y ufw; fi
ufw allow OpenSSH
ufw allow 21115:21117/tcp
ufw allow 21116/udp
ufw --force enable

echo "==> Dosyalar: $HEDEF"
mkdir -p "$HEDEF/data"
cp "$BURASI/docker-compose.yml" "$HEDEF/docker-compose.yml"
echo "HTC_SUNUCU=$SUNUCU" > "$HEDEF/.env"

echo "==> Başlat"
cd "$HEDEF"
docker compose pull
docker compose up -d

for _ in $(seq 1 30); do
  [ -s "$HEDEF/data/id_ed25519.pub" ] && break
  sleep 1
done
chmod 600 "$HEDEF/data/id_ed25519" 2>/dev/null || true

echo
echo "Kurulum tamam. GitHub deposunda (Settings → Secrets and variables → Actions → Variables) şunları tanımlayın:"
echo "  HTC_SUNUCU  = $SUNUCU"
echo "  HTC_ANAHTAR = $(cat "$HEDEF/data/id_ed25519.pub")"
echo
echo "ÖNEMLİ: $HEDEF/data/id_ed25519 gizli anahtardır; yedekleyin, kimseyle paylaşmayın."
echo "Kaybolursa yeni anahtarla tüm istemcilerin yeniden derlenmesi gerekir."
