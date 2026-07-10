# Modelo de Datos: `Project`

El modelo `Project` representa la entidad de negocio principal de **ComposeDeck**. Cada instancia encapsula la información de identidad, ubicación en el sistema de archivos de Linux y configuración operativa de un archivo `docker-compose.yml` (o `compose.yaml`) administrado por la aplicación.

---

## 1. Ubicación y Estructura del Archivo

* **Archivo Fuente:** `lib/models/project.dart`
* **Inmutabilidad:** Todas las propiedades del modelo están marcadas como `final`, garantizando que las instancias sean inmutables tras su construcción para evitar efectos secundarios en el árbol de widgets y en la persistencia asíncrona.

---

## 2. Diccionario de Datos y Atributos

| Atributo | Tipo de Dato (`Dart`) | Nulabilidad | Descripción / Restricciones de Dominio |
| :--- | :--- | :--- | :--- |
| `id` | `String` | No nulo | Identificador único y determinista generado a partir de la marca de tiempo de alta y el hash de la ruta del archivo. |
| `name` | `String` | No nulo | Nombre semántico y amigable del proyecto, deducido automáticamente como el nombre del directorio padre o carpeta contenedora. |
| `path` | `String` | No nulo | Ruta absoluta en el sistema de archivos del host Linux hacia el archivo `.yml` o `.yaml` (ej. `/home/gardic/docker/app/docker-compose.yml`). |
| `engine` | `String` | No nulo | Cadena en minúsculas que define el motor o binario CLI asignado. Valores permitidos en el dominio: `'docker'` o `'podman'`. |

---

## 3. Especificación de Constructores y Métodos de Fábrica (`Factory Methods`)

| Constructor / Método | Parámetros de Entrada | Tipo de Retorno | Responsabilidad y Lógica Interna |
| :--- | :--- | :--- | :--- |
| `const Project(...)` | `required String id`, `name`, `path`, `engine` | `Project` | Constructor canónico principal de la clase para instanciación directa e inmutable. |
| `Project.fromPath(...)` | `required String path`, `required String engine` | `Project` | Método de fábrica inteligente que procesa una ruta absoluta desde `FilePicker`, extrae el nombre de la carpeta contenedora con `Platform.pathSeparator`, normaliza el motor a minúsculas (`toLowerCase()`) y genera un `id` único combinando milisegundos y `hashCode`. |
| `Project.fromJson(...)` | `Map<String, dynamic> json` | `Project` | Constructor de deserialización para reconstruir objetos en memoria a partir de los registros de almacenamiento del archivo local `projects.json`. |

---

## 4. Métodos de Serialización e Inmutabilidad

| Método | Argumentos | Tipo de Retorno | Descripción |
| :--- | :--- | :--- | :--- |
| `toJson()` | Ninguno | `Map<String, dynamic>` | Convierte la instancia en un mapa primitivo compatible con la codificación JSON (`jsonEncode`). |
| `copyWith(...)` | `String? id`, `name`, `path`, `engine` | `Project` | Crea un nuevo clon exacto de la instancia actual, permitiendo sobrescribir selectivamente cualquiera de sus campos sin modificar el objeto original. |

---

## 5. Implementación del Modelo en Dart (`dart`)

A continuación se presenta la implementación de referencia del archivo `lib/models/project.dart`:

```dart
import 'dart:io';

class Project {
  final String id;
  final String name;
  final String path;
  final String engine; // 'docker' o 'podman'

  const Project({
    required this.id,
    required this.name,
    required this.path,
    required this.engine,
  });

  /// Método de fábrica que construye un proyecto deduciendo su nombre desde el
  /// sistema de archivos y asignando una clave de identificación única.
  factory Project.fromPath({
    required String path,
    required String engine,
  }) {
    final file = File(path);
    final parentDir = file.parent;
    final segments = parentDir.path.split(Platform.pathSeparator);
    final folderName = segments.isNotEmpty && segments.last.isNotEmpty
        ? segments.last
        : 'Proyecto';
    
    // Generador de ID determinista sin requerir paquetes externos como uuid
    final uniqueId = '${DateTime.now().millisecondsSinceEpoch}_${path.hashCode}';

    return Project(
      id: uniqueId,
      name: folderName,
      path: path,
      engine: engine.toLowerCase(),
    );
  }

  /// Deserializa un mapa JSON proveniente de StorageService en una instancia de Project.
  factory Project.fromJson(Map<String, dynamic> json) {
    return Project(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Sin nombre',
      path: json['path'] as String? ?? '',
      engine: json['engine'] as String? ?? 'docker',
    );
  }

  /// Serializa la instancia a un formato de mapa compatible con JSON.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'path': path,
      'engine': engine,
    };
  }

  /// Crea una nueva copia del proyecto modificando selectivamente sus propiedades.
  Project copyWith({
    String? id,
    String? name,
    String? path,
    String? engine,
  }) {
    return Project(
      id: id ?? this.id,
      name: name ?? this.name,
      path: path ?? this.path,
      engine: engine ?? this.engine,
    );
  }
}
```
