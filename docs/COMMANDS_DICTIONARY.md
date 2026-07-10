# Diccionario de Comandos de ComposeDeck

Este documento constituye el glosario y diccionario de referencia exhaustivo para todos los comandos shell subyacentes invocados por el motor de subprocesos (`Process.run`) de **ComposeDeck**, así como los comandos de CLI del SDK de Flutter necesarios para el ciclo de vida de desarrollo, pruebas y construcción nativa en Linux.

---

## 1. Comandos del Ciclo de Vida de Contenedores (`Docker / Podman Compose`)

Cada acción ejecutada desde la interfaz de usuario de `ProjectDetailsScreen` o del `DashboardScreen` se traduce internamente en una invocación al ejecutable CLI seleccionado por el usuario (`docker` o `podman`) apuntando al archivo de configuración YAML del proyecto mediante la bandera `-f <ruta_absoluta>`.

### Tabla de Comandos y Subprocesos Operativos

| Acción en la Interfaz (UI) | Binario Subyacente (`engine`) | Argumentos Estándar Invocados | Propósito / Comportamiento en el Host |
| :--- | :--- | :--- | :--- |
| **Up (-d)** (Inciar proyecto) | `docker` / `podman` | `['compose', '-f', path, 'up', '-d']` | Levanta todos los servicios, redes y volúmenes definidos en el archivo YAML en modo desacoplado (*detached mode*). |
| **Stop** (Detener servicios) | `docker` / `podman` | `['compose', '-f', path, 'stop']` | Envía señales `SIGTERM` a los contenedores activos del proyecto para detener su ejecución sin destruir las instancias. |
| **Down** (Destruir proyecto) | `docker` / `podman` | `['compose', '-f', path, 'down']` | Detiene y elimina de forma definitiva los contenedores, interfaces de red virtuales y volúmenes efímeros asociados. |
| **Consultar Estado (`ps`)** | `docker` / `podman` | `['compose', '-f', path, 'ps', '--format', 'json']` | Consulta el estado instantáneo de los contenedores para determinar si están corriendo (`isRunning`), extraer puertos e iluminar el Dashboard. |
| **Consultar Logs en Vivo** | `docker` / `podman` | `['compose', '-f', path, 'logs', '--tail', '200', service]` | Extrae las últimas 200 líneas de la salida estándar (`stdout` y `stderr`) del servicio o contenedor especificado en el modal. |

---

## 2. Sintaxis y Ejemplos de Ejecución Subyacente en Shell (`bash`)

A continuación se detalla la sintaxis exacta con la que la clase `ComposeRunnerService` construye las listas de parámetros para `Process.run` dentro del sistema operativo Linux:

### 2.1 Iniciar Proyecto Desacoplado (`Up -d`)
```bash
# Ejemplo con motor Docker (ejecutado por Process.run)
docker compose -f /home/gardic/Documentos/GitHub/Proyecto/docker-compose.yml up -d

# Ejemplo equivalente con Podman
podman compose -f /home/gardic/Documentos/GitHub/Proyecto/docker-compose.yml up -d
```
* **Comportamiento:** Si las imágenes no existen localmente, el motor descargará las capas desde el registro y lanzará las instancias en segundo plano.

### 2.2 Consulta de Estado Estructurada (`ps --format json`)
Para evitar fallos por cambios estéticos en las tablas de texto de las distintas versiones de Docker, `ComposeDeck` prioriza la consulta en formato JSON:

```bash
docker compose -f /home/gardic/Documentos/GitHub/Proyecto/docker-compose.yml ps --format json
```
* **Nota técnica:** Si el motor de contenedores instalado (como versiones antiguas de `podman-compose`) no soporta `--format json`, la capa de servicio detectará el fallo y activará el analizador heurístico de texto plano por columnas (`_parseTextPsOutput`).

### 2.3 Obtención y Recorte de Logs por Servicio (`logs --tail 200`)
```bash
docker compose -f /home/gardic/Documentos/GitHub/Proyecto/docker-compose.yml logs --tail 200 web_backend
```
* **Comportamiento:** Limita el búfer de lectura a las últimas 200 líneas para optimizar la memoria y evitar congelamientos en el área de texto monoespaciado (`SelectableText`) de la UI de Flutter.

---

## 3. Comandos de la CLI de Flutter para Desarrollo y Compilación

Para mantener y compilar **ComposeDeck** como aplicación nativa de escritorio GTK en Linux, se utilizan las siguientes instrucciones oficiales del framework:

### Tabla de Comandos de Desarrollo Flutter

| Comando CLI | Argumentos / Opciones | Descripción y Caso de Uso |
| :--- | :--- | :--- |
| `flutter pub get` | Ninguno | Descarga e instala en caché las dependencias externas definidas en `pubspec.yaml` (ej. `path_provider`, `file_picker`). |
| `flutter analyze` | `--no-fatal-infos` | Ejecuta el analizador estático de código Dart para detectar errores de sintaxis, advertencias lógicas y violaciones de linter. |
| `flutter test` | `test/widget_test.dart` | Ejecuta la batería de pruebas unitarias y de widgets de Flutter en un entorno sin cabecera gráfico (Headless). |
| `flutter run` | `-d linux` | Compila e inicia la aplicación nativa en ventana GTK en modo depuración con soporte de *Hot Reload* (`r`) y *Hot Restart* (`R`). |
| `flutter build linux` | `--release` | Compila el código Dart a código de máquina nativo AOT (`x64`) optimizado en rendimiento, empaquetado en `/build/linux/x64/release/bundle/`. |
| `flutter clean` | Ninguno | Elimina el directorio `build/` y los archivos intermedios del compilador CMake para resolver corrupción de caché. |

---

## 4. Ejemplos de Diagnóstico y Limpieza con Flutter CLI

### 4.1 Análisis y Corrección Estática de Código (`flutter analyze`)
Antes de realizar cualquier confirmación de código (*commit*), se debe verificar que el proyecto esté libre de incidencias:

```bash
/home/gardic/development/flutter/bin/flutter analyze
```
**Salida esperada de éxito:**
```bash
Analyzing ComposeDeck...
No issues found! (ran in 1.2s)
```

### 4.2 Limpieza Total de Caché y Recompilación Limpia (`flutter clean`)
Si los archivos autogenerados de Linux o CMake presentan problemas tras actualizar librerías del sistema en Pop!_OS:

```bash
flutter clean && flutter pub get
rm -rf linux/flutter/ephemeral
flutter run -d linux
```
