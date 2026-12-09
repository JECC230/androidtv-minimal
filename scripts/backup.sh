#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
#  backup.sh — Respaldo del estado de paquetes y launcher de tu TV
#
#  Uso:
#    ./scripts/backup.sh <IP:PUERTO>
#
#  Crea:  ./backups/<fabricante_modelo>-<fecha>/
#           device.txt               marca, modelo, versión de Android
#           home-activity.txt        launcher (HOME) activo al momento del respaldo
#           home-candidates.txt      todas las actividades HOME instaladas
#           packages-*.txt           listas de paquetes (instalados, deshabilitados…)
#           actions.log              bitácora de cambios (la llena el agente)
#           restore.sh               script que revierte todo a este estado
#
#  La carpeta backups/ está en .gitignore: nunca se sube a GitHub.
# ─────────────────────────────────────────────────────────────
set -euo pipefail

[ $# -ge 1 ] || { echo "Uso: $0 <IP:PUERTO>" >&2; exit 1; }
TARGET="$1"
case "$TARGET" in *:*) ;; *) TARGET="${TARGET}:5555" ;; esac

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

command -v adb >/dev/null 2>&1 || { echo "✗ adb no está instalado." >&2; exit 2; }

adb connect "$TARGET" >/dev/null 2>&1 || true
STATE="$(adb -s "$TARGET" get-state 2>&1 | tr -d '\r' || true)"
if [ "$STATE" != "device" ]; then
  echo "✗ La TV no está conectada/autorizada (estado: ${STATE})." >&2
  echo "  Ejecuta primero: ./scripts/connect.sh ${TARGET}" >&2
  exit 3
fi

# adb shell sin consumir stdin y sin \r
ash() { adb -s "$TARGET" shell "$@" </dev/null 2>/dev/null | tr -d '\r'; }
prop() { ash getprop "$1"; }
pkgs() { ash pm list packages "$@" | sed -n 's/^package://p' | sort -u; }

MANUFACTURER="$(prop ro.product.manufacturer)"
BRAND="$(prop ro.product.brand)"
MODEL="$(prop ro.product.model)"
DEVICE="$(prop ro.product.device)"
ANDROID="$(prop ro.build.version.release)"
SDK="$(prop ro.build.version.sdk)"
CHAR="$(prop ro.build.characteristics)"
FINGERPRINT="$(prop ro.build.fingerprint)"

SAFE_NAME="$(printf '%s_%s' "${MANUFACTURER:-tv}" "${MODEL:-unknown}" | tr -c 'A-Za-z0-9._-' '_' | sed 's/__*/_/g; s/_$//')"
STAMP="$(date +%Y%m%d-%H%M%S)"
OUT="${REPO_ROOT}/backups/${SAFE_NAME}-${STAMP}"
mkdir -p "$OUT"

echo "→ Respaldando ${MANUFACTURER} ${MODEL} (Android ${ANDROID}, SDK ${SDK}) en:"
echo "  ${OUT}"

cat > "$OUT/device.txt" <<EOF
backup_date=${STAMP}
manufacturer=${MANUFACTURER}
brand=${BRAND}
model=${MODEL}
device=${DEVICE}
android_release=${ANDROID}
sdk=${SDK}
characteristics=${CHAR}
fingerprint=${FINGERPRINT}
EOF

printf '%s\n' "$TARGET" > "$OUT/target.txt"

# Launcher activo (última línea = componente paquete/actividad)
HOME_ACT="$(ash cmd package resolve-activity --brief \
  -a android.intent.action.MAIN -c android.intent.category.HOME | tail -n 1)"
printf '%s\n' "$HOME_ACT" > "$OUT/home-activity.txt"
ash cmd package query-activities --brief \
  -a android.intent.action.MAIN -c android.intent.category.HOME > "$OUT/home-candidates.txt" || true

# Listas de paquetes
pkgs            > "$OUT/packages-installed.txt"   # instalados para el usuario actual
pkgs -u         > "$OUT/packages-all.txt"         # incluye desinstalados para el usuario
pkgs -d         > "$OUT/packages-disabled.txt"    # deshabilitados ANTES de cualquier cambio
pkgs -e         > "$OUT/packages-enabled.txt"
pkgs -s         > "$OUT/packages-system.txt"
pkgs -3         > "$OUT/packages-thirdparty.txt"
ash pm list packages -f | sed 's/^package://' | sort > "$OUT/packages-paths.txt"

if [ ! -s "$OUT/packages-installed.txt" ]; then
  echo "✗ No se pudo leer la lista de paquetes. Respaldo incompleto." >&2
  exit 4
fi

printf '# Bitácora de cambios — %s %s — creado %s\n' "$MANUFACTURER" "$MODEL" "$STAMP" > "$OUT/actions.log"

# ─────────────────────────── restore.sh ───────────────────────────
{
  echo '#!/usr/bin/env bash'
  echo "# restore.sh — generado por backup.sh el ${STAMP}"
  echo "# Dispositivo: ${MANUFACTURER} ${MODEL} (Android ${ANDROID}, SDK ${SDK})"
  cat <<'RESTORE'
#
# Revierte la TV al estado de este respaldo:
#   1. Rehabilita todo paquete deshabilitado DESPUÉS del respaldo.
#   2. Reinstala (install-existing) paquetes de sistema quitados para el usuario.
#   3. Restablece el launcher original como HOME.
#   4. (Opcional) Desinstala apps de terceros instaladas después del respaldo.
#
# Uso:
#   ./restore.sh [IP:PUERTO] [--dry-run] [--uninstall-new]
#     IP:PUERTO        si la IP cambió; por defecto usa la de target.txt
#     --dry-run        solo muestra lo que haría
#     --uninstall-new  también desinstala apps de terceros nuevas (p. ej. AT4K/Projectivy)
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
TARGET=""
DRY=0
UNINSTALL_NEW=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY=1 ;;
    --uninstall-new) UNINSTALL_NEW=1 ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) TARGET="$arg" ;;
  esac
done
[ -n "$TARGET" ] || TARGET="$(head -n 1 "$HERE/target.txt")"
case "$TARGET" in *:*) ;; *) TARGET="${TARGET}:5555" ;; esac

adb connect "$TARGET" >/dev/null 2>&1 || true
STATE="$(adb -s "$TARGET" get-state 2>&1 | tr -d '\r' || true)"
if [ "$STATE" != "device" ]; then
  echo "✗ TV no conectada/autorizada en ${TARGET} (estado: ${STATE}). Acepta el aviso en pantalla y reintenta." >&2
  exit 3
fi

ash() { adb -s "$TARGET" shell "$@" </dev/null 2>&1 | tr -d '\r'; }
pkgs() { ash pm list packages "$@" | sed -n 's/^package://p' | sort -u; }
run() {
  if [ "$DRY" -eq 1 ]; then echo "  [dry-run] adb shell $*"; else ash "$@"; fi
}
log() { [ "$DRY" -eq 1 ] || printf '%s RESTORE %s\n' "$(date +%Y-%m-%dT%H:%M:%S)" "$*" >> "$HERE/actions.log"; }

EXPECTED_MODEL="$(sed -n 's/^model=//p' "$HERE/device.txt")"
CURRENT_MODEL="$(ash getprop ro.product.model)"
if [ "$EXPECTED_MODEL" != "$CURRENT_MODEL" ]; then
  echo "✗ Este respaldo es de «${EXPECTED_MODEL}» pero la TV conectada es «${CURRENT_MODEL}». Abortando." >&2
  exit 4
fi

echo "→ Restaurando ${CURRENT_MODEL} en ${TARGET} $( [ "$DRY" -eq 1 ] && echo '(simulación)')"

# 1. Rehabilitar paquetes deshabilitados después del respaldo
COUNT=0
for pkg in $(pkgs -d); do
  if ! grep -Fxq "$pkg" "$HERE/packages-disabled.txt"; then
    echo "  ↺ habilitando ${pkg}"
    OUT="$(run pm enable --user 0 "$pkg")"
    case "$OUT" in *rror*|*xception*) OUT="$(run pm enable "$pkg")" ;; esac
    [ -n "$OUT" ] && echo "    ${OUT}"
    log "enable ${pkg}"
    COUNT=$((COUNT + 1))
  fi
done
echo "  ✓ ${COUNT} paquete(s) rehabilitado(s)"

# 2. Reinstalar paquetes que estaban instalados y ya no lo están
COUNT=0
CURRENT_INSTALLED="$(pkgs)"
while IFS= read -r pkg; do
  [ -n "$pkg" ] || continue
  if ! printf '%s\n' "$CURRENT_INSTALLED" | grep -Fxq "$pkg"; then
    echo "  ↺ reinstalando ${pkg}"
    run cmd package install-existing "$pkg"
    log "install-existing ${pkg}"
    COUNT=$((COUNT + 1))
  fi
done < "$HERE/packages-installed.txt"
echo "  ✓ ${COUNT} paquete(s) reinstalado(s)"

# 3. Restaurar launcher original
HOME_ACT="$(head -n 1 "$HERE/home-activity.txt")"
case "$HOME_ACT" in
  */*)
    case "$HOME_ACT" in
      *ResolverActivity*) echo "  ℹ Al respaldar no había launcher predeterminado fijo; se omite." ;;
      *)
        echo "  ↺ launcher HOME → ${HOME_ACT}"
        OUT="$(run cmd package set-home-activity "$HOME_ACT")"
        [ -n "$OUT" ] && echo "    ${OUT}"
        log "set-home-activity ${HOME_ACT}"
        ;;
    esac
    ;;
  *) echo "  ℹ No hay launcher registrado en el respaldo; se omite." ;;
esac

# 4. Apps de terceros instaladas después del respaldo
NEW_APPS=""
for pkg in $(pkgs -3); do
  grep -Fxq "$pkg" "$HERE/packages-thirdparty.txt" || NEW_APPS="${NEW_APPS} ${pkg}"
done
if [ -n "$NEW_APPS" ]; then
  if [ "$UNINSTALL_NEW" -eq 1 ]; then
    for pkg in $NEW_APPS; do
      echo "  ✗ desinstalando ${pkg}"
      if [ "$DRY" -eq 1 ]; then echo "  [dry-run] adb uninstall ${pkg}"; else adb -s "$TARGET" uninstall "$pkg"; fi
      log "uninstall ${pkg}"
    done
  else
    echo "  ℹ Apps instaladas después del respaldo (se conservan):${NEW_APPS}"
    echo "    Para quitarlas: $0 ${TARGET} --uninstall-new"
  fi
fi

[ "$DRY" -eq 1 ] || ash input keyevent KEYCODE_HOME >/dev/null
echo "✓ Restauración completa. Reinicia la TV para confirmar: adb -s ${TARGET} reboot"
RESTORE
} > "$OUT/restore.sh"
chmod +x "$OUT/restore.sh"

echo "✓ Respaldo completo"
echo "  Paquetes instalados : $(wc -l < "$OUT/packages-installed.txt" | tr -d ' ')"
echo "  Ya deshabilitados   : $(wc -l < "$OUT/packages-disabled.txt" | tr -d ' ')"
echo "  Launcher actual     : ${HOME_ACT}"
echo "  Para revertir       : ${OUT#"$REPO_ROOT"/}/restore.sh"
echo "BACKUP_DIR=${OUT}"
