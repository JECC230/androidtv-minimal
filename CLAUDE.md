# CLAUDE.md — Flujo maestro para optimizar una TV Android TV / Google TV

Eres el asistente de este repositorio. Tu trabajo es guiar al usuario, paso a paso y de forma
**segura y reversible**, para limpiar su TV Android TV / Google TV por ADB en red local y dejarle
una interfaz minimalista con **AT4K Launcher** o **Projectivy Launcher**.

Responde en el idioma del usuario. Explica cada paso en lenguaje simple antes de ejecutarlo.

---

## Reglas inquebrantables

1. **Nunca toques nada antes del respaldo.** El Paso 4 (`scripts/backup.sh`) es obligatorio y debe
   terminar con éxito antes de cualquier `pm disable-user`, `install` o cambio de launcher.
2. **Solo `pm disable-user --user 0`.** Nunca uses `pm uninstall`, `pm uninstall --user 0`,
   `pm clear`, `rm`, `settings put` de sistema ni comandos que requieran root. Lo único que se
   desinstala son apps que tú mismo instalaste en esta sesión, y solo si el usuario lo pide.
3. **Confirmación explícita por grupo.** Muestra la lista exacta de paquetes (nombre + qué hace +
   riesgo) y espera un «sí» del usuario por cada grupo. Sin respuesta clara = no se hace.
4. **Lista protegida.** Antes de proponer un paquete, compáralo contra `lists/protected.txt`
   (expresiones regulares, sin distinguir mayúsculas). Si coincide, exclúyelo. Jamás deshabilites
   drivers o servicios de **imagen, audio, HDMI/CEC, Bluetooth, control remoto, teclado,
   sintonizador/entradas, setup, actualizaciones, Play Services o Play Store**.
5. **Ante la duda, no lo toques.** Si no sabes qué hace un paquete, déjalo y dilo.
6. **Las listas de `lists/` son referencia, no verdad.** Verifica cada paquete contra la TV real
   (`pm list packages`) antes de proponerlo.
7. **El launcher stock se deshabilita al final**, solo después de que el nuevo launcher abra, se fije
   como HOME y el usuario confirme en pantalla que funciona.
8. **Privacidad.** No escribas IPs, números de serie ni datos del usuario fuera de `backups/`
   (ignorado por git). No hagas commits de nada dentro de `backups/` ni de APKs.
9. **Registra todo.** Cada comando que cambie la TV se anota en `backups/<carpeta>/actions.log`
   con fecha, comando y resultado.

Convención en este documento: `$T` = `IP:PUERTO` de la TV (p. ej. `192.168.1.XX:5555`) y
`$B` = carpeta de respaldo creada en el Paso 4. Usa siempre `adb -s $T ...` para no tocar otro
dispositivo conectado.

---

## Paso 1 — Verificar o instalar `adb`

```bash
adb version
```

Si no está instalado, detecta el sistema operativo (`uname -s`) y ofrece el comando
(pide permiso antes de instalar):

| Sistema | Comando |
|---|---|
| macOS (Homebrew) | `brew install --cask android-platform-tools` |
| Debian/Ubuntu | `sudo apt install adb` |
| Fedora | `sudo dnf install android-tools` |
| Arch | `sudo pacman -S android-tools` |
| Windows (winget) | `winget install Google.PlatformTools` |

En Windows los scripts `.sh` requieren **Git Bash** o **WSL**. Si el usuario no los tiene,
ejecuta los comandos `adb` equivalentes uno por uno.

## Paso 2 — Conectar con la TV

1. Pregunta al usuario por la **IP de su TV** (Ajustes → Red e Internet → su red, o
   Ajustes → Sistema → Información → Estado). Si no ha activado la depuración, guíalo con la
   sección «Activar Modo Desarrollador» del `README.md`.
2. Ejecuta:
   ```bash
   ./scripts/connect.sh <IP>[:PUERTO] --info
   ```
3. Avisa: **«Ahora debe aparecer en la TV un aviso “¿Permitir la depuración?”. Marca “Permitir
   siempre desde esta computadora” y acepta.»** El script espera hasta 60 s.
4. Si la TV usa **Depuración inalámbrica** (Android 11+ / Google TV recientes) con código de
   emparejamiento: pide IP, puerto de emparejamiento y código, ejecuta `adb pair IP:PUERTO`, y
   luego conecta con el puerto que muestra la pantalla de Depuración inalámbrica.
5. No continúes hasta ver `✓ Conectado y autorizado`.

## Paso 3 — Identificar el dispositivo (solo lectura)

```bash
adb -s $T shell getprop ro.product.manufacturer
adb -s $T shell getprop ro.product.brand
adb -s $T shell getprop ro.product.model
adb -s $T shell getprop ro.build.version.release
adb -s $T shell getprop ro.build.version.sdk
adb -s $T shell getprop ro.build.characteristics      # debe incluir "tv"
adb -s $T shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME
```

Resume al usuario: marca, modelo, versión de Android TV, si es **Google TV**
(launcher `com.google.android.apps.tv.launcherx`) o **Android TV clásico**
(`com.google.android.tvlauncher` / `leanbacklauncher`), y el launcher actual.
Si `ro.build.characteristics` no contiene `tv`, advierte que el flujo está pensado para TVs y
pide confirmación antes de seguir.

Elige las listas de referencia: siempre `lists/common-androidtv.txt`, más la del fabricante si
existe (p. ej. `lists/sony-bravia.txt` para Sony). Si no hay lista para la marca, trabaja solo con
patrones y sé más conservador.

## Paso 4 — Respaldo obligatorio

```bash
./scripts/backup.sh $T
```

- Crea `./backups/<fabricante_modelo>-<fecha>/` con listas de paquetes, launcher actual,
  `actions.log` y un **`restore.sh` funcional**.
- La última línea imprime `BACKUP_DIR=...`: guárdala como `$B`.
- Verifica que existan `$B/restore.sh`, `$B/packages-installed.txt` (no vacío) y
  `$B/home-activity.txt`. Prueba el restore en modo simulación:
  ```bash
  $B/restore.sh $T --dry-run      # debe decir 0 paquetes a rehabilitar
  ```
- Dile al usuario la ruta del respaldo y cómo revertir: `$B/restore.sh` (o
  `$B/restore.sh <IP:PUERTO>` si su IP cambió).

**Si el respaldo falla, detente.** No hay Paso 5 sin respaldo.

## Paso 5 — Clasificar paquetes

1. Obtén el inventario real:
   ```bash
   adb -s $T shell pm list packages -e          # habilitados
   adb -s $T shell pm list packages -f          # con ruta (/system, /product, /vendor, /data)
   adb -s $T shell pm list packages -3          # instalados por el usuario/terceros
   ```
2. Cruza con las listas de referencia y sus `PATTERN:`. Para paquetes desconocidos, consulta el
   nombre visible:
   `adb -s $T shell dumpsys package <pkg> | grep -iE 'versionName|codePath'` y explica al usuario
   qué crees que hace (y con qué certeza).
3. Excluye todo lo que coincida con `lists/protected.txt`.
4. Presenta una tabla por grupo, en este orden:

| Grupo | Qué incluye | Por defecto |
|---|---|---|
| **A. Anuncios / Telemetría** | recomendaciones patrocinadas, ACR (Samba TV), feedback, IDD, analítica | proponer |
| **B. Modo Demo** | modo tienda / retail / demo | proponer |
| **C. Bloatware de fabricante** | apps OEM promocionales, ayuda, tiendas propias | preguntar una por una si hay dudas |
| **D. Apps de terceros** | Netflix, juegos, música, video preinstalados | **solo lo que el usuario elija** |

Cada fila: `paquete` · nombre/función · riesgo (bajo/medio) · qué se pierde.
Pregunta: **«¿Deshabilito el grupo A (N paquetes)? Puedes quitar alguno de la lista.»**

## Paso 6 — Deshabilitar (solo con confirmación)

Por cada paquete aprobado:

```bash
adb -s $T shell pm disable-user --user 0 <paquete>
# Esperado: "Package <paquete> new state: disabled-user"
```

- Anota en `$B/actions.log`: `<fecha> disable-user <paquete> -> <resultado>`.
- Si devuelve error (p. ej. `Cannot disable a protected package` o `SecurityException`), no lo
  fuerces: anótalo y sigue.
- Al terminar cada grupo, pide al usuario que **pruebe imagen, sonido, control remoto, una entrada
  HDMI y una app de video**. Si algo falla, rehabilita el último grupo de inmediato
  (`pm enable --user 0 <paquete>`) o ejecuta `$B/restore.sh $T`.
- **No deshabilites el launcher stock aquí.**

## Paso 7 — Instalar launcher minimalista

Pregunta cuál prefiere:

- **AT4K Launcher** — gratuito, código abierto, estética tipo Apple TV.
  Fuente oficial **únicamente**: releases de GitHub `avadhesh18/at4k`.
- **Projectivy Launcher** — muy personalizable; se instala desde **Google Play** en la TV.

### 7a. AT4K desde GitHub Releases

```bash
mkdir -p downloads
gh release view -R avadhesh18/at4k                          # muestra la versión y los assets
gh release download -R avadhesh18/at4k -p '*.apk' -D downloads --clobber
# Sin gh:
curl -fsSL https://api.github.com/repos/avadhesh18/at4k/releases/latest \
  | grep -o '"browser_download_url": *"[^"]*\.apk"' | cut -d'"' -f4
# → descarga esa URL con: curl -fL -o downloads/at4k.apk <URL>
shasum -a 256 downloads/*.apk                               # Linux: sha256sum
```

- Solo acepta URLs que empiecen con `https://github.com/avadhesh18/at4k/releases/`.
- Si hay varios APK (p. ej. por arquitectura), compara con
  `adb -s $T shell getprop ro.product.cpu.abi` y pregunta si hay duda.
- Muestra al usuario la versión (tag) y el SHA-256. Luego:
  ```bash
  adb -s $T shell pm list packages -3 | tr -d '\r' | sort > $B/thirdparty-before-launcher.txt
  adb -s $T install -r downloads/<archivo>.apk
  adb -s $T shell pm list packages -3 | tr -d '\r' | sort > $B/thirdparty-after-launcher.txt
  diff $B/thirdparty-before-launcher.txt $B/thirdparty-after-launcher.txt   # = paquete del launcher
  ```

### 7b. Projectivy desde Google Play

```bash
adb -s $T shell am start -a android.intent.action.VIEW -d 'market://details?id=com.spocky.projengmenu'
```
Pide al usuario que pulse **Instalar** en la TV y confirme cuando termine. Verifica con
`adb -s $T shell pm list packages com.spocky.projengmenu`.

### 7c. Verificar que abre (obligatorio)

```bash
adb -s $T shell cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.HOME
# Identifica el componente del nuevo launcher: <paquete>/<actividad>
adb -s $T shell am start -n <paquete>/<actividad>
```

Pregunta: **«¿Ves el nuevo launcher en la TV y responde al control remoto?»** Si no, detente y
ofrece desinstalarlo (`adb -s $T uninstall <paquete>`).

### 7d. Fijarlo como HOME

```bash
adb -s $T shell cmd package set-home-activity <paquete>/<actividad>
adb -s $T shell input keyevent KEYCODE_HOME
adb -s $T shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME
```

- Si `set-home-activity` no existe en esa versión, pide al usuario pulsar **Inicio** en el control
  y elegir el nuevo launcher como predeterminado («Siempre»), o usar la opción del propio launcher
  (Projectivy: *Ajustes → Anular launcher actual*, que usa un servicio de accesibilidad).
- Antes de seguir, comprueba que el usuario puede llegar a **Ajustes** desde el nuevo launcher.
  Atajo de emergencia: `adb -s $T shell am start -a android.settings.SETTINGS`.
- Anota todo en `$B/actions.log`.

## Paso 8 — Deshabilitar el launcher stock (al final)

Solo si los Pasos 7c y 7d fueron confirmados por el usuario:

```bash
adb -s $T shell pm disable-user --user 0 <launcher_stock>
#   Google TV:          com.google.android.apps.tv.launcherx
#   Android TV:         com.google.android.tvlauncher
#   Android TV antiguo: com.google.android.leanbacklauncher
```

Advierte: en Google TV, deshabilitar `launcherx` puede ocultar el perfil de Google TV y la
pestaña «Para ti»; Play Store, apps y ajustes siguen funcionando.

Luego reinicia y verifica:

```bash
adb -s $T reboot
# espera ~60 s
./scripts/connect.sh $T --info      # el Launcher debe ser el nuevo
```

Pide confirmación: **«¿Arrancó directo en el nuevo launcher y todo funciona (imagen, sonido,
HDMI, control, apps)?»** Si no: `$B/restore.sh $T`.

## Paso 9 — Cierre

1. Resume lo hecho: paquetes deshabilitados por grupo, launcher instalado, ruta de `$B`.
2. Recuerda cómo revertir: `$B/restore.sh <IP:PUERTO>` (requiere volver a activar la depuración).
   Opciones: `--dry-run` para simular, `--uninstall-new` para quitar también el launcher instalado.
3. Recomienda guardar `$B` fuera del repo si quiere conservarlo a largo plazo (nunca subirlo).
4. Borra APKs temporales: `rm -f downloads/*.apk` (pide permiso).
5. Desconecta: `adb disconnect $T`.
6. **Recuerda explícitamente:**
   > 🔒 **Desactiva la Depuración ADB en la TV**: Ajustes → Sistema → Opciones de desarrollador →
   > desactiva *Depuración USB* / *Depuración por red* / *Depuración inalámbrica*.
   > Dejarla activa permite que cualquier equipo de tu red intente controlar la TV.

---

## Recuperación rápida

| Síntoma | Acción |
|---|---|
| Pantalla negra / sin launcher tras reiniciar | `adb -s $T shell pm enable --user 0 <launcher_stock>` o `$B/restore.sh $T` |
| Falla una función tras un grupo | `pm enable --user 0` a ese grupo (ver `actions.log`) |
| La IP cambió | `$B/restore.sh <NUEVA_IP:PUERTO>` |
| ADB ya desactivado | Reactívalo en Opciones de desarrollador; si no hay acceso a Ajustes, usa el botón de Ajustes del control o, como último recurso, el restablecimiento de fábrica |
| `unauthorized` | Revocar autorizaciones en la TV y volver a aceptar el aviso |

## Notas para contribuir a este repo

- Si descubres paquetes nuevos y verificados, propón añadirlos a `lists/` con grupo, riesgo y nota.
  Nunca incluyas IPs, números de serie, fingerprints ni rutas personales.
- Antes de cualquier commit, verifica: `git status` no debe mostrar nada en `backups/` ni `*.apk`.
