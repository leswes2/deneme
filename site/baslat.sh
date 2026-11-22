#!/usr/bin/env bash
cd "$(dirname "$0")" || exit 1

if [ -z "$ANAHTAR" ] || [ ${#ANAHTAR} -lt 24 ]; then
  echo "HATA: ANAHTAR secret'ı yok veya kısa (en az 24 karakter)."
  echo "Secret'ı ekle, sonra Codespace'i yeniden başlat."
  exit 1
fi

if ! command -v node >/dev/null 2>&1; then
  echo "HATA: node bulunamadı."
  exit 1
fi

if [ ! -f ./cloudflared ]; then
  echo "cloudflared indiriliyor..."
  case "$(uname -m)" in
    x86_64) DOSYA="cloudflared-linux-amd64" ;;
    aarch64|arm64) DOSYA="cloudflared-linux-arm64" ;;
    *) echo "HATA: desteklenmeyen işlemci: $(uname -m)"; exit 1 ;;
  esac
  if ! curl -fsSL -o cloudflared "https://github.com/cloudflare/cloudflared/releases/latest/download/$DOSYA"; then
    echo "HATA: cloudflared indirilemedi."
    rm -f cloudflared
    exit 1
  fi
  chmod +x cloudflared
fi

mkdir -p logs

node server.js &
SITE_PID=$!
node admin.js &
ADMIN_PID=$!

trap 'kill $SITE_PID $ADMIN_PID 2>/dev/null' INT TERM EXIT

echo "Hazır. Durdurmak için Ctrl+C."
wait -n
