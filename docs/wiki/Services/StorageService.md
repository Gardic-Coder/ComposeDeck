# Servicio de Persistencia Local: `StorageService`

`StorageService` es la capa de infraestructura del Núcleo (`Core`) responsable de gestionar el almacenamiento persistente de los proyectos registrados por el usuario en **ComposeDeck**. Cumpliendo con la directriz arquitectónica de **no utilizar bases de datos relacionales como SQLite en el MVP**, este servicio opera de forma asíncrona serializando y deserializando modelos `Project` hacia y desde un único archivo local estructurado en formato JSON.

---

## 1. Ubicación y Dependencias

* **Archivo Fuente:** `lib/core/storage_service.dart`
* **Dependencia Externa Principal:** Paquete oficial `path_provider` (utilizado para resolver rutas de directorios seguras y estandarizadas del sistema operativo host Linux).
* **Librerías Nativas:** `dart:io` (`File`, `Platform.pathSeparator`) y `dart:convert` (`jsonDecode`, `JsonEncoder.withIndent`).

---

## 2. Ruta y Ubicación Estándar en el Sistema Linux

Para garantizar que los archivos de configuración no se eliminen al actualizar la aplicación ni requieran permisos de superusuario (`sudo`), el servicio invoca el método `getApplicationSupportDirectory()` del paquete `path_provider`.

En entornos de escritorio Linux basados en especificaciones **XDG (freedesktop.org)** como **Pop!_OS** y **Ubuntu**, el archivo de persistencia se almacena en las siguientes rutas absolutas del usuario:

```bash
# Ruta estándar según variables de entorno XDG
$XDG_DATA_HOME/composedeck/projects.json

# Ruta por defecto en ausencia de variable XDG (Home del usuario regular)
~/.local/share/composedeck/projects.json
```

---

## 3. Diccionario de Métodos del Servicio

| Método | Parámetros | Tipo de Retorno | Descripción Operativa y Tolerancia a Fallos |
| :--- | :--- | :--- | :--- |
| `_getFile()` (Privado) | Ninguno | `Future<File>` | Consulta el directorio de soporte de la aplicación en el OS. Si el directorio `composedeck/` aún no existe, lo crea recursivamente (`directory.create(recursive: true)`) y retorna la referencia al archivo `projects.json`. |
| `loadProjects()` | Ninguno | `Future<List<Project>>` | Lee el archivo JSON desde el disco. Si el archivo no existe, está vacío o su contenido está corrupto, captura la excepción internamente (`try / catch`) y retorna una lista vacía `[]` sin interrumpir la UI ni bloquear la aplicación. |
| `saveProjects(...)` | `List<Project> projects` | `Future<void>` | Recibe una lista en memoria de objetos `Project`, los convierte en mapas primitivos (`p.toJson()`) y los escribe en disco codificados con sangría limpia (`JsonEncoder.withIndent('  ')`) para facilitar inspecciones manuales o auditorías. |
| `addProject(...)` | `Project project` | `Future<void>` | Carga la lista actual y evalúa si ya existe un proyecto con la misma ruta absoluta (`p.path == project.path`). Si existe, **actualiza** el registro existente (evitando duplicados en el Dashboard); en caso contrario, **agrega** el nuevo objeto y guarda la lista. |
| `removeProject(...)` | `String id` | `Future<void>` | Carga la lista actual desde el disco, elimina cualquier proyecto cuyo identificador coincida exactamente (`p.id == id`) usando `removeWhere()`, y sobrescribe inmediatamente el archivo `projects.json`. |

---

## 4. Estructura y Formato del Archivo JSON (`projects.json`)

Debido a la codificación formateada producida por `JsonEncoder.withIndent('  ')`, el archivo `projects.json` en disco mantiene una estructura legible y estandarizada en bloques JSON:

```json
[
  {
    "id": "1720641112345_1289341021",
    "name": "ComposeDeck",
    "path": "/home/gardic/Documentos/GitHub/Proyecto/docker-compose.yml",
    "engine": "docker"
  },
  {
    "id": "1720641998123_998123412",
    "name": "Local-Postgres-Cluster",
    "path": "/home/gardic/databases/postgres/docker-compose.yml",
    "engine": "podman"
  }
]
```

---

## 5. Implementación de Referencia y Manejo de Corrupción (`dart`)

A continuación se expone la implementación de la clase `StorageService`, destacando el bloque de blindaje `try / catch` en `loadProjects` que previene el cierre inesperado (*crash*) de la aplicación si el usuario edita o corrompe manualmente el archivo JSON:

```dart
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../models/project.dart';

class StorageService {
  static const String _fileName = 'projects.json';

  Future<File> _getFile() async {
    final directory = await getApplicationSupportDirectory();
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return File('${directory.path}${Platform.pathSeparator}$_fileName');
  }

  Future<List<Project>> loadProjects() async {
    try {
      final file = await _getFile();
      if (!await file.exists()) {
        return [];
      }
      final content = await file.readAsString();
      if (content.trim().isEmpty) {
        return [];
      }
      final List<dynamic> jsonList = jsonDecode(content);
      return jsonList
          .map((json) => Project.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      // Blindaje de resiliencia: si el archivo fue truncado o corrompido,
      // se recupera de forma limpia retornando una lista vacía.
      return [];
    }
  }

  Future<void> saveProjects(List<Project> projects) async {
    final file = await _getFile();
    final jsonList = projects.map((p) => p.toJson()).toList();
    final content = const JsonEncoder.withIndent('  ').convert(jsonList);
    await file.writeAsString(content);
  }

  Future<void> addProject(Project project) async {
    final projects = await loadProjects();
    
    // Prevención de duplicados por coincidencia de ruta absoluta
    final index = projects.indexWhere((p) => p.path == project.path);
    if (index != -1) {
      projects[index] = project;
    } else {
      projects.add(project);
    }
    
    await saveProjects(projects);
  }

  Future<void> removeProject(String id) async {
    final projects = await loadProjects();
    projects.removeWhere((p) => p.id == id);
    await saveProjects(projects);
  }
}
```
