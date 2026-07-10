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
      // Si el archivo está corrupto o se produce un error al leer, retornamos una lista vacía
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
    
    // Si ya existe un proyecto con la misma ruta, lo actualizamos en vez de duplicarlo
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
