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
    
    // Generador simple de ID único sin requerir dependencias externas
    final uniqueId = '${DateTime.now().millisecondsSinceEpoch}_${path.hashCode}';

    return Project(
      id: uniqueId,
      name: folderName,
      path: path,
      engine: engine.toLowerCase(),
    );
  }

  factory Project.fromJson(Map<String, dynamic> json) {
    return Project(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Sin nombre',
      path: json['path'] as String? ?? '',
      engine: json['engine'] as String? ?? 'docker',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'path': path,
      'engine': engine,
    };
  }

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
