# Configuración e Instalación de ComposeDeck en Linux

Esta guía proporciona el procedimiento exhaustivo y paso a paso para preparar el entorno de desarrollo, compilar y ejecutar **ComposeDeck** en distribuciones de escritorio Linux basadas en Debian/Ubuntu (con especial enfoque en **Pop!_OS** y **Ubuntu LTS**).

---

## 1. Requisitos Previos y Dependencias del Sistema

Antes de compilar o ejecutar el código fuente de ComposeDeck, el sistema host debe contar con las herramientas de desarrollo de Linux, el SDK de Flutter y al menos un motor de contenedores activo (**Docker** o **Podman**).

### Tabla de Requisitos del Entorno

| Componente | Versión Mínima / Especificación | Propósito en el Proyecto |
| :--- | :--- | :--- |
| **Sistema Operativo** | Linux (Pop!_OS 22.04+, Ubuntu 22.04 LTS+) | Sistema host nativo para ventanas GTK 3 (X11 / Wayland). |
| **Flutter SDK** | Canal `stable` (Dart 3.0+) | Framework de desarrollo y compilador nativo de escritorio (`linux-x64`). |
| **Librerías GTK & C++** | `libgtk-3-dev`, `clang`, `cmake`, `ninja-build` | Herramientas de compilación de C++ requeridas por la capa nativa de Flutter para Linux. |
| **Docker Engine** | Docker 20.10+ (y el plugin `docker-compose-v2`) | Motor principal de contenedores gestionado a través de comandos CLI. |
| **Podman (Opcional)** | Podman 4.0+ (`podman-compose` / `podman compose`) | Motor alternativo sin demonio (rootless) soportado nativamente por la aplicación. |

---

## 2. Instalación de las Herramientas de Compilación Linux

Ejecuta el siguiente bloque de comandos en la terminal del sistema host para instalar el compilador C++, el generador Ninja y las cabeceras de desarrollo de GTK 3:

```bash
sudo apt update && sudo apt install -y \
  curl \
  git \
  unzip \
  xz-utils \
  zip \
  libglu1-mesa \
  clang \
  cmake \
  ninja-build \
  pkg-config \
  libgtk-3-dev
```

> [!IMPORTANT]
> Si `libgtk-3-dev` o `pkg-config` no están instalados, el comando `flutter run -d linux` fallará durante la etapa de compilación de CMake al no poder vincular las dependencias gráficas del sistema.

---

## 3. Instalación y Configuración de Flutter SDK en Linux

Si aún no cuentas con el SDK de Flutter instalado globalmente, realiza los siguientes pasos:

### 3.1 Descarga y Extracción del SDK

```bash
# Crear directorio de desarrollo (si no existe)
mkdir -p ~/development && cd ~/development

# Descargar la última versión estable del SDK para Linux
curl -O https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.24.0-stable.tar.xz

# Extraer el archivo comprimido
tar xf flutter_linux_3.24.0-stable.tar.xz && rm flutter_linux_3.24.0-stable.tar.xz
```

### 3.2 Configuración de la Variable de Entorno `PATH`

Añade el binario de Flutter al `PATH` en tu archivo `~/.bashrc` (o `~/.zshrc` si utilizas Zsh):

```bash
echo 'export PATH="$HOME/development/flutter/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

Verifica la instalación ejecutando:

```bash
flutter --version
flutter doctor -v
```

Asegúrate de que la sección **[✓] Linux Toolchain - develop for Linux desktop** muestre una marca de verificación verde.

---

## 4. Configuración de los Motores de Contenedores

ComposeDeck interactúa con el sistema operativo mediante el lanzamiento de subprocesos (`Process.run`) que invocan el cliente CLI del motor seleccionado en cada tarjeta de proyecto.

### 4.1 Configuración de Docker Engine & Docker Compose V2

1. **Instalación de paquetes oficiales (Ubuntu/Pop!_OS):**
   ```bash
   sudo apt update && sudo apt install -y docker.io docker-compose-v2
   ```

2. **Habilitación del servicio `docker.service`:**
   ```bash
   sudo systemctl enable --now docker.service
   ```

3. **Configuración de Permisos de Usuario (Sin `sudo`):**
   Dado que las aplicaciones de escritorio de Flutter se ejecutan en el contexto del usuario actual del entorno gráfico (sin privilegios de superusuario), el usuario del sistema debe pertenecer al grupo `docker`:
   ```bash
   sudo usermod -aG docker $USER
   ```
   > [!WARNING]
   > Tras ejecutar `usermod`, debes cerrar sesión en el sistema y volver a iniciarla (o ejecutar temporalmente `newgrp docker` en tu terminal) para que los permisos sobre el socket `/var/run/docker.sock` surtan efecto.

### 4.2 Configuración de Podman & Podman Compose (Alternativa)

Si prefieres utilizar una arquitectura sin demonio (rootless):

```bash
sudo apt update && sudo apt install -y podman podman-compose
```

Para asegurar que Podman pueda resolver redes y volúmenes de usuario rootless sin problemas, habilita el socket de usuario:

```bash
systemctl --user enable --now podman.socket
```

---

## 5. Clonado del Repositorio y Compilación

Una vez completada la preparación del sistema host, procede a descargar e inicializar el código fuente del proyecto:

### 5.1 Obtener el Código Fuente y Dependencias de Dart

```bash
# Clonar el repositorio local o remoto
git clone https://github.com/Gardic-Coder/ComposeDeck.git
cd ComposeDeck

# Descargar e instalar las dependencias del archivo pubspec.yaml
flutter pub get
```

### 5.2 Ejecución en Modo Depuración (Debug Mode)

Para arrancar la aplicación con recarga en caliente (`Hot Reload`) y herramientas de diagnóstico de Dart activas:

```bash
flutter run -d linux
```

### 5.3 Compilación del Paquete de Distribución (Release Bundle)

Para generar el binario independiente nativo optimizado (`linux-x64`):

```bash
flutter build linux --release
```

El ejecutable autolimitado y los recursos (librerías compartidas e iconos) se generarán en la siguiente ruta absoluta dentro del directorio del proyecto:
```bash
build/linux/x64/release/bundle/composedeck
```

Puedes ejecutar este archivo binario directamente desde la terminal o asociarlo a un archivo de escritorio (`.desktop`) para integrarlo al menú de aplicaciones emergente de Pop!_OS/Ubuntu:

```bash
./build/linux/x64/release/bundle/composedeck
```
