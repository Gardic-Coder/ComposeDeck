# Manual de Resolución de Problemas (Troubleshooting)

Este documento detalla las incidencias comunes, códigos de error y excepciones operativas que pueden presentarse durante la compilación, ejecución o interacción con procesos de **Docker** y **Podman** en **ComposeDeck**.

---

## 1. Tabla Resumen de Incidencias Frecuentes

| Síntoma / Mensaje de Error | Causa Raíz Probable | Severidad | Acción Preventiva / Correctiva |
| :--- | :--- | :--- | :--- |
| `bind: address already in use` | Conflicto de puertos en el host (ej. puerto `5432` o `80` ocupado por un servicio nativo u otro contenedor). | **Alta** | Identificar y detener el proceso en conflicto con `lsof` o cambiar el mapeo de puertos en `docker-compose.yml`. |
| `permission denied while trying to connect to the Docker daemon socket` | El usuario gráfico de Pop!_OS no tiene permisos de lectura/escritura en `/var/run/docker.sock`. | **Crítica** | Añadir el usuario al grupo `docker` y reiniciar sesión (`sudo usermod -aG docker $USER`). |
| `Cannot connect to the Docker daemon at unix:///var/run/docker.sock` | El demonio `docker.service` o `podman.socket` está detenido o no se inició con el sistema. | **Crítica** | Iniciar el demonio del sistema operativo (`sudo systemctl start docker`). |
| `El ejecutable "docker" no se encontró en el PATH` | La aplicación GUI fue lanzada desde un entorno que no hereda las variables de entorno `$PATH` del shell del usuario. | **Media** | Verificar variables de entorno en Wayland/X11 o lanzar `composedeck` desde terminal. |
| `CMake Error at CMakeLists.txt... pkg-config not found` | Faltan las dependencias de desarrollo de GTK 3 (`libgtk-3-dev`) necesarias para compilar en Linux. | **Crítica** | Instalar paquetes de compilación: `sudo apt install libgtk-3-dev pkg-config`. |
| `podman: "compose" is not a podman command` | El motor Podman está instalado pero falta el módulo o wrapper `podman-compose`. | **Media** | Instalar el paquete complementario: `sudo apt install podman-compose`. |

---

## 2. Diagnóstico y Solución Detallada por Categoría

### 2.1 Conflicto de Puertos en el Host (`bind: address already in use`)

#### Descripción del Problema
Al presionar el botón **Up (-d)** en la pantalla de detalles del proyecto, `ComposeDeck` captura una excepción con un código de salida `exitCode != 0` y muestra en el diálogo de error el mensaje:
```bash
Conflicto de puertos: uno de los puertos especificados ya está en uso en el host.
Error response from daemon: driver failed programming external connectivity on endpoint ... bind: address already in use
```

#### Diagnóstico
El puerto solicitado en la sección `ports:` del archivo `docker-compose.yml` (por ejemplo, `5432:5432` para PostgreSQL o `8080:80` para un servidor web) ya está reservado por un proceso local en tu sistema operativo Linux.

#### Solución Paso a Paso
1. **Identificar el proceso local que ocupa el puerto:**
   Ejecuta en tu terminal el comando `lsof` indicando el puerto en conflicto (ej. `5432`):
   ```bash
   sudo lsof -i :5432
   ```
   O de forma alternativa con `netstat` / `ss`:
   ```bash
   sudo ss -tlpn | grep 5432
   ```

2. **Detener el servicio en conflicto (si es un servicio nativo de Linux):**
   Si el puerto está ocupado por una instancia nativa de PostgreSQL corriendo de fondo en tu Pop!_OS:
   ```bash
   sudo systemctl stop postgresql
   ```

3. **Modificar el archivo `docker-compose.yml` (Alternativa recomendada si necesitas ambos servicios):**
   Edita el archivo `docker-compose.yml` del proyecto para mapear el puerto del contenedor a un puerto libre en el host (ej. `5433:5432`):
   ```yaml
   services:
     db:
       image: postgres:15
       ports:
         - "5433:5432" # [Puerto Host Libre] : [Puerto Contenedor]
   ```

---

### 2.2 Demonio de Contenedores Inaccesible o Sin Permisos (`permission denied`)

#### Descripción del Problema
El intento de listar servicios (`ps`) o levantar proyectos (`Up -d`) arroja un error de conexión con el socket del demonio:
```bash
Permiso denegado al interactuar con el demonio de contenedores:
permission denied while trying to connect to the Docker daemon socket at unix:///var/run/docker.sock
```

#### Causa Raíz
Por motivos de seguridad en Linux, el socket UNIX `/var/run/docker.sock` pertenece al usuario `root` y al grupo `docker`. Si inicias `ComposeDeck` como tu usuario regular del entorno de escritorio de Pop!_OS sin pertenecer al grupo, el subproceso `Process.run` es rechazado por el kernel.

#### Solución Paso a Paso
1. **Verificar el estado del servicio `docker.service`:**
   ```bash
   sudo systemctl status docker
   ```
   Si el estado es `inactive (dead)`, inicia el servicio y habilítalo en el arranque:
   ```bash
   sudo systemctl enable --now docker
   ```

2. **Añadir el usuario actual al grupo de seguridad `docker`:**
   ```bash
   sudo usermod -aG docker $USER
   ```

3. **Aplicar los nuevos privilegios del grupo inmediatamente:**
   Para que el entorno gráfico absorba el nuevo grupo sin reiniciar la PC, ejecuta un inicio de sesión de grupo en la terminal desde la que lanzas Flutter:
   ```bash
   newgrp docker
   flutter run -d linux
   ```
   *(Nota: Para que el icono del escritorio en Pop!_OS funcione sin terminal, deberás cerrar sesión de Wayland/X11 y volver a entrar).*

---

### 2.3 Problemas de Ejecución con Podman (`compose` not found / Rootless socket)

#### Descripción del Problema
Si se registra un proyecto seleccionando **Podman** como motor, pero al ejecutar un comando la consola nativa reporta:
```bash
Error: podman: "compose" is not a podman command. See podman --help
```

#### Solución Paso a Paso
1. **Instalar el puente de emulación `podman-compose`:**
   Podman v3/v4 requiere el paquete de Python `podman-compose` para procesar archivos YAML de Docker Compose usando la CLI de Podman:
   ```bash
   sudo apt update && sudo apt install -y podman-compose
   ```

2. **Verificar que Podman esté disponible en modo sin demonio (Rootless):**
   Si los comandos de red o volúmenes en Podman fallan con errores de cgroups v2, asegúrate de haber inicializado los espacios de nombres del usuario:
   ```bash
   podman system migrate
   systemctl --user enable --now podman.socket
   ```

---

### 2.4 Errores de Compilación de Flutter en GTK/Linux

#### Descripción del Problema
Al ejecutar `flutter run -d linux` o `flutter build linux --release`, el proceso se detiene de forma prematura con errores de enlazado de CMake:
```bash
CMake Error at /usr/share/cmake/Modules/FindPkgConfig.cmake:603 (message):
  A required package was not found
Call Stack (most recent call first):
  linux/CMakeLists.txt:24 (pkg_check_modules)
```

#### Solución Paso a Paso
Esto ocurre cuando se ha instalado Flutter en una instalación limpia de Pop!_OS / Ubuntu que aún no posee las cabeceras de C++ de GTK. Instala el paquete de desarrollo y limpia la caché del proyecto:

```bash
sudo apt install -y build-essential pkg-config libgtk-3-dev
flutter clean
flutter pub get
flutter run -d linux
```

---

## 3. Guía para Depuración Rápida (Debug Mode in IDE)

Si encuentras un comportamiento anómalo en la lógica asíncrona de `ComposeRunnerService` o de la UI, puedes inspeccionar el flujo de subprocesos y el estado interno mediante el modo de depuración:

1. Inicia la aplicación con logs detallados de terminal:
   ```bash
   flutter run -d linux --verbose
   ```
2. Si un modal de logs o un diálogo de error no se renderiza correctamente, inspecciona el árbol de widgets abriendo **Flutter DevTools** en el navegador a través de la URI de depuración mostrada en la terminal (`http://127.0.0.1:XXXXX/devtools/`).
