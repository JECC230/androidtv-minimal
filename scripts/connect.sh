#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
#  connect.sh — Conecta a una TV Android TV / Google TV por ADB (red local)
#
#  Uso:
#    ./scripts/connect.sh <IP[:PUERTO]>        # puerto por defecto: 5555
#    ./scripts/connect.sh <IP:PUERTO> --info   # además muestra marca/modelo/versión
#
#  Si tu TV usa "Depuración inalámbrica" con código de emparejamiento
#  (Android 11+), primero empareja:  adb pair <IP>:<PUERTO_DE_EMPAREJAMIENTO>
# ─────────────────────────────────────────────────────────────
set -euo pipefail

usage() {
  echo "Uso: $0 <IP[:PUERTO]> [--info]" >&2
  exit 1
}

[ $# -ge 1 ] || usage
TARGET="$1"
SHOW_INFO="${2:-}"

case "$TARGET" in
  *:*) ;;
  *) TARGET="${TARGET}:5555" ;;
esac

if ! command -v adb >/dev/null 2>&1; then
  echo "✗ adb no está instalado. Consulta README.md → Requisitos." >&2
  exit 2
fi

echo "→ Conectando a ${TARGET} ..."
adb connect "$TARGET" >/dev/null 2>&1 || true

# Espera hasta 60 s a que el usuario acepte el diálogo "¿Permitir depuración?"
STATE="unknown"
WARNED=0
for _ in $(seq 1 30); do
  STATE="$(adb -s "$TARGET" get-state 2>&1 | tr -d '\r' || true)"
  case "$STATE" in
    device) break ;;
    *unauthorized*)
      if [ "$WARNED" -eq 0 ]; then
        echo "⏳ Acepta el aviso «¿Permitir la depuración?» en la pantalla de la TV"
        echo "   (marca «Permitir siempre desde esta computadora»)."
        WARNED=1
      fi
      ;;
    *offline*|*"not found"*|*"no devices"*)
      adb connect "$TARGET" >/dev/null 2>&1 || true
      ;;
  esac
  sleep 2
done

if [ "$STATE" != "device" ]; then
  echo "✗ No se pudo conectar (estado: ${STATE})." >&2
  echo "  Revisa: misma red Wi-Fi/LAN, Depuración USB/de red activa en la TV, IP correcta." >&2
  echo "  Si tu TV muestra «Depuración inalámbrica» con código, usa primero: adb pair <IP:PUERTO>" >&2
  exit 3
fi

echo "✓ Conectado y autorizado: ${TARGET}"

if [ "$SHOW_INFO" = "--info" ]; then
  prop() { adb -s "$TARGET" shell getprop "$1" 2>/dev/null | tr -d '\r'; }
  echo "  Fabricante : $(prop ro.product.manufacturer)"
  echo "  Marca      : $(prop ro.product.brand)"
  echo "  Modelo     : $(prop ro.product.model)"
  echo "  Android    : $(prop ro.build.version.release) (SDK $(prop ro.build.version.sdk))"
  echo "  Tipo       : $(prop ro.build.characteristics)"
  HOME_ACT="$(adb -s "$TARGET" shell cmd package resolve-activity --brief \
    -a android.intent.action.MAIN -c android.intent.category.HOME 2>/dev/null | tr -d '\r' | tail -n 1)"
  echo "  Launcher   : ${HOME_ACT:-desconocido}"
fi
