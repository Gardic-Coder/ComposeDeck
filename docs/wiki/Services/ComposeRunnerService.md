# Servicio de Orquestación de Subprocesos: `ComposeRunnerService`

`ComposeRunnerService` es la capa del Núcleo (`Core`) e Infraestructura de **ComposeDeck** encargada de la comunicación directa con el sistema operativo Linux. Su responsabilidad única y exclusiva es lanzar, monitorear y gestionar subprocesos de terminal (`child processes`) del ejecutable CLI (`docker` o `podman`), parsear flujos de salida de texto y JSON, y sanear los mensajes de error para que la capa de interfaz de usuario (`UI`) los presente de forma inteligible.

---

## 1. Ubicación y Dependencias

* **Archivo Fuente:** `lib/core/compose_runner_service.dart`
* **Librerías Nativas Invocadas:** `dart:io` (`Process.run`, `ProcessException`, `FileSystemException`) y `dart:convert` (`jsonDecode`).

---

## 2. Modelos de Resultado de la Capa de Servicio

Para desacoplar la UI de los tipos nativos de `dart:io` (`ProcessResult`), el servicio define y retorna clases de resultado fuertemente tipadas:

### 2.1 `ComposeResult`
Encapsula el resultado de la ejecución de comandos generales (`up`, `down`, `stop`, `logs`).

| Propiedad | Tipo | Descripción |
| :--- | :--- | :--- |
| `exitCode` | `int` | Código numérico retornado por el kernel tras finalizar el subproceso (`0` indica éxito absoluto). |
| `stdout` | `String` | Flujo completo capturado de la salida estándar del comando shell. |
| `stderr` | `String` | Flujo capturado del canal de error estándar, conteniendo trazas del demonio o advertencias. |
| `success` | `bool` | Indicador booleano calculado como `exitCode == 0`. |
| `errorMessage` | `String` (Getter) | Devuelve una versión limpia y amigable para el desarrollador, obtenida al procesar `stderr` por `_cleanErrorString()`. |

### 2.2 `ContainerItem` & `PsResult`
Modelan las instancias activas descubiertas al inspeccionar el estado con `compose ps`.

| Clase | Propiedad | Tipo | Descripción |
| :--- | :--- | :--- | :--- |
| **`ContainerItem`** | `name` | `String` | Nombre único asignado por el motor al contenedor (ej. `composedeck-db-1`). |
| | `service` | `String` | Nombre del servicio tal como se definió en el archivo `docker-compose.yml` (ej. `db` o `backend`). |
| | `state` | `String` | Estado general del contenedor en el host (ej. `running`, `exited`, `created`). |
| | `status` | `String` | Cadena detallada de tiempo de actividad o código de salida (ej. `Up 4 hours`, `Exited (0) 5 minutes ago`). |
| | `ports` | `String` | Cadena con las asignaciones de puertos y protocolos (ej. `0.0.0.0:5432->5432/tcp`). |
| | `isRunning` | `bool` (Getter) | Evalúa `true` si `state == 'running'` o si `status` comienza por `'up'`. |
| **`PsResult`** | `containers` | `List<ContainerItem>` | Lista inmutable con todos los contenedores pertenecientes al proyecto en evaluación. |
| | `rawOutput` | `String` | Cadena cruda devuelta en `stdout` / `stderr`, preservada para inspección en consola nativa. |

---

## 3. Diccionario de Métodos Públicos de Orquestación

| Método Público | Parámetros | Tipo de Retorno | Descripción Operativa |
| :--- | :--- | :--- | :--- |
| `up(...)` | `Project project` | `Future<ComposeResult>` | Invoca en modo desacoplado `['compose', '-f', project.path, 'up', '-d']`. |
| `down(...)` | `Project project` | `Future<ComposeResult>` | Invoca la destrucción de recursos `['compose', '-f', project.path, 'down']`. |
| `stop(...)` | `Project project` | `Future<ComposeResult>` | Invoca la detención suave (`SIGTERM`) de servicios `['compose', '-f', project.path, 'stop']`. |
| `logs(...)` | `Project project`, `String serviceName` | `Future<ComposeResult>` | Consulta los últimos 200 registros en vivo `['compose', '-f', project.path, 'logs', '--tail', '200', serviceName]`. |
| `ps(...)` | `Project project` | `Future<PsResult>` | Ejecuta el comando de inspección estructurada y activa el analizador híbrido (JSON / Texto) para obtener la lista de `ContainerItem`. |

---

## 4. Arquitectura Interna y Manejo de Excepciones (`_runComposeCommand`)

El método central privado `_runComposeCommand` centraliza toda invocación a la clase nativa `Process.run` y está envuelto en bloques `try / catch` robustos capaces de capturar y clasificar anomalías del sistema operativo de escritorio Linux:

```dart
Future<ComposeResult> _runComposeCommand(
  Project project,
  List<String> arguments,
) async {
  try {
    final result = await Process.run(
      project.engine, // 'docker' o 'podman'
      ['compose', '-f', project.path, ...arguments],
    );
    return ComposeResult(
      exitCode: result.exitCode,
      stdout: result.stdout.toString(),
      stderr: result.stderr.toString(),
      success: result.exitCode == 0,
    );
  } on ProcessException catch (e) {
    // Se dispara si el binario (ej. 'podman') no existe en las rutas $PATH de Linux
    return ComposeResult(
      exitCode: e.errorCode,
      stdout: '',
      stderr: 'No se pudo ejecutar "${project.engine} compose". '
              'Verifica que "${project.engine}" esté instalado y accesible en el PATH del sistema.\n'
              'Detalle técnico: ${e.message}',
      success: false,
    );
  } on FileSystemException catch (e) {
    // Se dispara por fallos a nivel de archivos o permisos de lectura en la ruta del .yml
    return ComposeResult(
      exitCode: -1,
      stdout: '',
      stderr: 'Error del sistema de archivos al intentar acceder a la ruta: ${project.path}\n'
              'Detalle: ${e.message}',
      success: false,
    );
  } catch (e) {
    return ComposeResult(
      exitCode: -1,
      stdout: '',
      stderr: 'Ocurrió un error inesperado al lanzar el comando: $e',
      success: false,
    );
  }
}
```

---

## 5. Algoritmos de Sanitización y Parseo

### 5.1 Limpieza Inteligente de Errores (`_cleanErrorString`)
Cuando la terminal de un motor como Docker o Podman devuelve errores (`exitCode != 0`), suele saturar el canal `stderr` con secuencias de escape ANSI para colores, animaciones de barras de carga (`[+] Running 0/1`) y advertencias ruidosas. `_cleanErrorString()` aplica una tubería de 4 etapas:
1. **Limpieza Regex ANSI:** Elimina todo carácter de escape y código cromático con `r'\x1B(?:[@-Z\\-_]|\[[0-?]*[ -/]*[@-~])'`.
2. **Filtrado de Ruido Operativo:** Omite líneas que comienzan con `[+]`, `|-`, o porcentajes de descarga de capas (`^\d+/\d+`).
3. **Mapeo Heurístico de Errores Comunes:**
   * Si detecta `"address already in use"`, devuelve un aviso explícito en español advirtiendo sobre un **Conflicto de Puertos en el host**.
   * Si detecta `"permission denied"`, advierte sobre falta de permisos en el socket `/var/run/docker.sock`.
   * Si detecta `"cannot connect to the docker daemon"`, instruye que el servicio `docker.service` no está en ejecución.
4. **Trunking (Colapso de Líneas):** Si el error resultante supera las 8 líneas de longitud, conserva las primeras 8 y colapsa el resto anexando el aviso `... (X líneas adicionales ocultas)` para no desbordar el modal de la UI.

### 5.2 Parseo Híbrido de Salida `ps` (`_parseJsonPsOutput` vs `_parseTextPsOutput`)
Debido a que la especificación de salida de `docker compose ps` varía drásticamente entre Docker Compose v1, Docker Compose v2 (en Go) y `podman-compose`, `ComposeRunnerService.ps()` implementa una estrategia de doble paso:

1. **Intento Estructurado JSON (`_parseJsonPsOutput`):**
   * Evalúa si la salida de `docker compose ps --format json` es un array JSON `[...]` o una secuencia de objetos JSON por línea (*JSON Lines / NDJSON*).
   * Para cada objeto, extrae de forma segura el nombre (`Name`), el servicio (`Service` o desde `Labels['com.docker.compose.service']`), el estado (`State`) y los puertos (`Publishers` formateados como `IP:TargetPort->PublishedPort/Protocol`).
   * Si el campo `Service` no se encuentra o viene como `"unknown"` / `"servicio"`, invoca una rutina de rescate `_extractServiceFromName()` que deduce el servicio eliminando el prefijo del proyecto y el índice del contenedor (p. ej., de `composedeck-postgres-1` extrae `postgres`).

2. **Rescate Heurístico por Columnas de Texto (`_parseTextPsOutput`):**
   * Si el motor o versión no soporta `--format json`, el servicio analiza el texto crudo en busca de la fila de cabeceras (`NAME`, `SERVICE`, `STATUS`, `PORTS`).
   * Registra dinámicamente el índice de columna de inicio (`indexOf`) de cada cabecera.
   * Corta cada fila subsiguiente basándose en esos índices exactos de columna para evitar rupturas cuando los campos contienen espacios en blanco o múltiples asignaciones de puerto.
