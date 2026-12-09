<div align="center">

# 📺 androidtv-minimal

**Limpia, optimiza y deja tu Android TV / Google TV con una interfaz minimalista tipo Apple TV,
guiado por Claude Code y ADB en tu red local. Sin root. Todo reversible.**

![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)
![Platform](https://img.shields.io/badge/platform-Android%20TV%20%7C%20Google%20TV-3DDC84)
![Root](https://img.shields.io/badge/root-no%20requerido-blue)
![Reversible](https://img.shields.io/badge/cambios-100%25%20reversibles-success)

</div>

---

## ✨ Qué hace

Clonas el repo, ejecutas `claude` y el agente te guía por un flujo seguro:

1. 🔌 **Conecta** con tu TV por ADB en la red local (tú aceptas el permiso en pantalla).
2. 🔍 **Detecta** marca, modelo y versión de Android TV antes de tocar nada.
3. 💾 **Respalda** el estado actual en `./backups/<modelo-fecha>/` y genera un `restore.sh`.
4. 🧹 **Clasifica** los paquetes (Anuncios/Telemetría · Modo Demo · Bloat de fabricante · Apps de terceros)
   y **te pide confirmación** antes de deshabilitar cada grupo.
5. 🎨 **Instala** [AT4K Launcher](https://github.com/avadhesh18/at4k) o Projectivy Launcher, comprueba
   que funciona y solo entonces deshabilita el launcher original.
6. 🔒 **Te recuerda** desactivar la depuración ADB al terminar.

> Usa únicamente `pm disable-user`: nada se borra de la TV. Cualquier cambio se revierte con un comando.

## 🧭 Contenido

- [Requisitos](#-requisitos)
- [Activar el Modo Desarrollador y ADB](#-activar-el-modo-desarrollador-y-adb)
- [Uso con Claude Code en 3 pasos](#-uso-con-claude-code-en-3-pasos)
- [Uso manual de los scripts](#-uso-manual-de-los-scripts)
- [Revertir cambios](#-revertir-cambios-con-restoresh)
- [Estructura del repositorio](#-estructura-del-repositorio)
- [Advertencias de seguridad](#%EF%B8%8F-advertencias-de-seguridad)
- [Solución de problemas](#-solución-de-problemas)
- [Contribuir](#-contribuir)

## 📋 Requisitos

| | |
|---|---|
| **TV** | Cualquier televisor o dispositivo con Android TV o Google TV (Sony Bravia, TCL, Hisense, Philips, Xiaomi, Chromecast con Google TV, Nvidia Shield…) |
| **Red** | La computadora y la TV en la **misma red local** |
| **Computadora** | macOS, Linux o Windows (Windows: con **Git Bash** o **WSL** para los scripts `.sh`) |
| **ADB** | Android Platform Tools (el agente te ayuda a instalarlo) |
| **Claude Code** | [Instalado](https://docs.claude.com/en/docs/claude-code) y con sesión iniciada |
| **Opcional** | [`gh`](https://cli.github.com/) para descargar AT4K desde GitHub Releases |

<details>
<summary><b>Instalar ADB manualmente</b></summary>

```bash
# macOS
brew install --cask android-platform-tools
# Debian / Ubuntu
sudo apt install adb
# Fedora
sudo dnf install android-tools
# Arch
sudo pacman -S android-tools
# Windows (PowerShell)
winget install Google.PlatformTools
```
</details>

## 🛠 Activar el Modo Desarrollador y ADB

Los nombres de los menús varían ligeramente según la marca y la versión.

### 1. Activar el Modo Desarrollador

| Sistema | Ruta |
|---|---|
| **Google TV** (Chromecast, Sony 2021+, TCL, Hisense…) | Ajustes → Sistema → Información → **Compilación del SO de Android TV** |
| **Android TV** clásico | Ajustes → Preferencias del dispositivo → Información → **Compilación** |
| **Sony Bravia** | Ajustes → Sistema → Información → **Compilación** (o Configuración → Información) |

Pulsa **7 veces** sobre *Compilación* con el botón central del control hasta ver
«Ahora eres desarrollador».

### 2. Activar la depuración

Entra en **Ajustes → Sistema → Opciones de desarrollador** (en Android TV clásico:
*Preferencias del dispositivo → Opciones de desarrollador*) y activa **una** de estas:

- **Depuración USB**: en la mayoría de TVs, esto también habilita ADB por red en el puerto `5555`.
- **Depuración por red / ADB por red**: si aparece, actívala también.
- **Depuración inalámbrica** (Android 11+, algunos Google TV recientes): entra en ella, elige
  *Vincular dispositivo con código* y usa `adb pair <IP>:<PUERTO>` con el código que muestra la TV.

### 3. Anota la IP de la TV

Ajustes → Red e Internet → *tu red Wi-Fi o Ethernet* → **Dirección IP** (p. ej. `192.168.1.XX`).

> 💡 Asigna una IP fija a la TV en tu router para que no cambie entre sesiones.

## 🚀 Uso con Claude Code en 3 pasos

```bash
# 1. Clona el repositorio
git clone https://github.com/<tu-usuario>/androidtv-minimal.git
cd androidtv-minimal

# 2. Abre Claude Code
claude

# 3. Pídeselo
> Optimiza mi TV. La IP es 192.168.1.XX
```

Claude leerá [`CLAUDE.md`](CLAUDE.md) y seguirá el flujo seguro. Tú solo tienes que aceptar el
permiso en la TV y confirmar cada grupo de cambios.

## 🧰 Uso manual de los scripts

```bash
# Conectar y ver información del dispositivo
./scripts/connect.sh 192.168.1.XX --info

# Crear respaldo + restore.sh
./scripts/backup.sh 192.168.1.XX:5555

# Deshabilitar un paquete (después del respaldo)
adb -s 192.168.1.XX:5555 shell pm disable-user --user 0 <paquete>
```

Las listas de referencia están en [`lists/`](lists/):

| Archivo | Contenido |
|---|---|
| [`common-androidtv.txt`](lists/common-androidtv.txt) | Anuncios, recomendaciones, telemetría y apps opcionales de Google |
| [`sony-bravia.txt`](lists/sony-bravia.txt) | Samba TV, Sony IDD, modo demo y bloat de Sony |
| [`protected.txt`](lists/protected.txt) | Patrones que **nunca** se deshabilitan (imagen, audio, HDMI, BT, control, sintonizador…) |

> ⚠️ Son listas de **referencia**: los nombres cambian entre modelos y firmwares. Verifica siempre
> contra tu TV real (`adb shell pm list packages`).

## ↩️ Revertir cambios con `restore.sh`

Cada respaldo genera su propio `restore.sh`, que:

1. Rehabilita todos los paquetes deshabilitados después del respaldo.
2. Reinstala paquetes de sistema que se hayan quitado para el usuario.
3. Restablece el launcher original como pantalla de inicio.
4. Opcionalmente desinstala las apps instaladas después (AT4K / Projectivy).

```bash
# Simular primero
./backups/<modelo-fecha>/restore.sh --dry-run

# Revertir (usa la IP guardada en el respaldo)
./backups/<modelo-fecha>/restore.sh

# Si la IP cambió, y quitando también el launcher instalado
./backups/<modelo-fecha>/restore.sh 192.168.1.YY:5555 --uninstall-new
```

> Necesitas volver a activar la depuración ADB para usar `restore.sh`.
> El script verifica que el modelo conectado coincida con el del respaldo.

## 📁 Estructura del repositorio

```
androidtv-minimal/
├── CLAUDE.md               # Flujo maestro que sigue Claude Code
├── README.md
├── LICENSE                 # MIT
├── .gitignore              # Ignora backups/, *.apk, *.log, .env…
├── scripts/
│   ├── connect.sh          # Conectar y verificar ADB
│   └── backup.sh           # Respaldo + generación de restore.sh
├── lists/
│   ├── common-androidtv.txt
│   ├── sony-bravia.txt
│   └── protected.txt
└── backups/                # Local, NUNCA se sube (gitignored)
    └── <fabricante_modelo>-<fecha>/
        ├── device.txt
        ├── home-activity.txt
        ├── packages-*.txt
        ├── actions.log
        └── restore.sh
```

## ⚠️ Advertencias de seguridad

- **Úsalo bajo tu propia responsabilidad.** Este proyecto no está afiliado a Google, Sony, Apple
  ni a los autores de AT4K o Projectivy. Las marcas mencionadas pertenecen a sus dueños.
- **Nunca deshabilites** servicios de imagen, audio, HDMI/CEC, Bluetooth, control remoto, teclado,
  sintonizador, actualizaciones, Google Play Services o Play Store.
- **Desactiva la depuración ADB al terminar.** Con ADB por red activo, cualquier equipo de tu red
  puede pedir acceso a la TV.
- **Acepta el aviso de depuración solo si lo iniciaste tú**, desde tu computadora.
- **Descarga launchers solo de fuentes oficiales**: AT4K desde
  [GitHub Releases de `avadhesh18/at4k`](https://github.com/avadhesh18/at4k/releases); Projectivy
  desde Google Play.
- **No subas tus respaldos.** `backups/` contiene datos de tu TV y está en `.gitignore`.
- Algunas actualizaciones de firmware pueden rehabilitar paquetes o restaurar el launcher original.
  Repite el flujo si ocurre.
- Si algo sale mal y ya no tienes ADB, el último recurso es el **restablecimiento de fábrica**.

## 🩺 Solución de problemas

<details>
<summary><b><code>failed to connect</code> / <code>connection refused</code></b></summary>

- Comprueba que la TV y la computadora estén en la misma red y que la IP sea correcta.
- Desactiva y vuelve a activar la depuración USB / por red.
- En TVs con *Depuración inalámbrica*, el puerto no es 5555: usa el que muestra la TV
  (y `adb pair` la primera vez).
</details>

<details>
<summary><b><code>unauthorized</code></b></summary>

Acepta el aviso en la TV. Si no aparece: Opciones de desarrollador → *Revocar autorizaciones de
depuración*, luego `adb kill-server` y vuelve a conectar.
</details>

<details>
<summary><b>Al pulsar Inicio vuelve el launcher original</b></summary>

Algunos Google TV fuerzan su launcher. Opciones: fijar el HOME con
`cmd package set-home-activity`, deshabilitar el launcher stock (Paso 8 de `CLAUDE.md`) o usar
*Anular launcher actual* en los ajustes de Projectivy.
</details>

<details>
<summary><b>Pantalla en negro tras reiniciar</b></summary>

ADB sigue activo: ejecuta `./backups/<modelo-fecha>/restore.sh` o
`adb shell pm enable --user 0 <launcher_stock>`.
</details>

## 🤝 Contribuir

¡Los PR son bienvenidos! Especialmente listas para nuevas marcas (`lists/<marca>.txt`) con el
formato `paquete # GRUPO | RIESGO | nota`.

- Verifica cada paquete en un dispositivo real e indica modelo y versión de Android en el PR.
- **Nunca incluyas** IPs, números de serie, fingerprints, respaldos ni rutas personales.

## 📄 Licencia

[MIT](LICENSE)
