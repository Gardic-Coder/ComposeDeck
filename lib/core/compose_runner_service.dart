import 'dart:convert';
import 'dart:io';
import '../models/project.dart';

class ComposeResult {
  final int exitCode;
  final String stdout;
  final String stderr;
  final bool success;

  const ComposeResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
    required this.success,
  });

  String get errorMessage {
    if (stderr.trim().isNotEmpty) return stderr.trim();
    if (stdout.trim().isNotEmpty) return stdout.trim();
    return 'El comando falló con código de salida $exitCode';
  }
}

class ContainerItem {
  final String name;
  final String service;
  final String state;
  final String status;
  final String ports;

  const ContainerItem({
    required this.name,
    required this.service,
    required this.state,
    required this.status,
    required this.ports,
  });

  bool get isRunning =>
      state.toLowerCase() == 'running' || status.toLowerCase().startsWith('up');
}

class ComposeRunnerService {
  Future<ComposeResult> _runComposeCommand(
    Project project,
    List<String> arguments,
  ) async {
    final engine = project.engine.toLowerCase();
    String executable;
    List<String> args;

    if (engine == 'docker') {
      executable = 'docker';
      args = ['compose', '-f', project.path, ...arguments];
    } else if (engine == 'podman') {
      // Intentamos usar podman compose por defecto; si no, el usuario o el sistema
      // puede manejar podman-compose via alias
      executable = 'podman';
      args = ['compose', '-f', project.path, ...arguments];
    } else {
      executable = engine;
      args = ['-f', project.path, ...arguments];
    }

    try {
      final processResult = await Process.run(
        executable,
        args,
        workingDirectory: File(project.path).parent.path,
        runInShell: true,
      );

      return ComposeResult(
        exitCode: processResult.exitCode,
        stdout: processResult.stdout.toString(),
        stderr: processResult.stderr.toString(),
        success: processResult.exitCode == 0,
      );
    } on ProcessException catch (e) {
      // Excepción cuando el binario no existe en PATH o falla el proceso a nivel de OS
      return ComposeResult(
        exitCode: e.errorCode,
        stdout: '',
        stderr:
            'Error al ejecutar "$executable": ${e.message}. Asegúrate de que $executable esté instalado y accesible en el PATH del sistema o que el demonio esté en ejecución.',
        success: false,
      );
    } catch (e) {
      return ComposeResult(
        exitCode: -1,
        stdout: '',
        stderr: 'Error inesperado al ejecutar comando: $e',
        success: false,
      );
    }
  }

  Future<ComposeResult> up(Project project) async {
    return _runComposeCommand(project, ['up', '-d']);
  }

  Future<ComposeResult> stop(Project project) async {
    return _runComposeCommand(project, ['stop']);
  }

  Future<ComposeResult> down(Project project) async {
    return _runComposeCommand(project, ['down']);
  }

  Future<({List<ContainerItem> containers, ComposeResult rawResult})> ps(
    Project project,
  ) async {
    // Primero intentamos ps --format json (soportado por docker compose v2 moderno)
    final jsonResult = await _runComposeCommand(project, [
      'ps',
      '--format',
      'json',
    ]);

    if (jsonResult.success && jsonResult.stdout.trim().isNotEmpty) {
      try {
        final parsed = _parseJsonPsOutput(jsonResult.stdout);
        if (parsed.isNotEmpty) {
          return (containers: parsed, rawResult: jsonResult);
        }
      } catch (_) {
        // Si falla el parseo JSON, caemos en el parseo por defecto de texto o devolvemos vacío
      }
    }

    // Si falló el formato json o devolvió vacío, intentamos ps estándar
    final stdResult = await _runComposeCommand(project, ['ps']);
    final parsedStd = _parseTextPsOutput(stdResult.stdout);

    return (
      containers: parsedStd,
      rawResult: stdResult.success ? stdResult : jsonResult,
    );
  }

  List<ContainerItem> _parseJsonPsOutput(String stdout) {
    final List<ContainerItem> items = [];
    final lines = stdout.split('\n');

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      try {
        // Puede ser un array JSON o formato JSON Lines
        if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
          final List<dynamic> list = jsonDecode(trimmed);
          for (final item in list) {
            if (item is Map<String, dynamic>) {
              items.add(_containerItemMap(item));
            }
          }
        } else if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
          final Map<String, dynamic> map = jsonDecode(trimmed);
          items.add(_containerItemMap(map));
        }
      } catch (_) {
        continue;
      }
    }
    return items;
  }

  ContainerItem _containerItemMap(Map<String, dynamic> map) {
    final name = map['Name']?.toString() ?? map['name']?.toString() ?? 'N/A';
    final service =
        map['Service']?.toString() ?? map['service']?.toString() ?? 'N/A';
    final state =
        map['State']?.toString() ?? map['state']?.toString() ?? 'unknown';
    final status =
        map['Status']?.toString() ?? map['status']?.toString() ?? '';
    final ports =
        map['Ports']?.toString() ?? map['ports']?.toString() ?? '';

    return ContainerItem(
      name: name,
      service: service,
      state: state,
      status: status,
      ports: ports,
    );
  }

  List<ContainerItem> _parseTextPsOutput(String stdout) {
    final List<ContainerItem> items = [];
    final lines = stdout.split('\n');

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty ||
          trimmed.startsWith('NAME') ||
          trimmed.startsWith('CONTAINER ID') ||
          trimmed.startsWith('----------')) {
        continue;
      }

      // Ejemplo de salida Docker Compose V2 de texto:
      // NAME                 IMAGE               COMMAND                  SERVICE             CREATED             STATUS              PORTS
      // myapp-web-1          nginx:alpine        "/docker-entrypoint…"   web                 2 hours ago         Up 2 hours          0.0.0.0:80->80/tcp
      final parts = trimmed.split(RegExp(r'\s{2,}')).map((e) => e.trim()).toList();
      if (parts.length >= 4) {
        final name = parts[0];
        // En V2 generalmente SERVICE o STATUS están en índices posteriores
        String service = 'servicio';
        String status = '';
        String state = 'unknown';
        String ports = '';

        if (parts.length >= 6) {
          service = parts[3];
          status = parts[5];
          ports = parts.length > 6 ? parts[6] : '';
        } else if (parts.length >= 4) {
          service = parts[1];
          status = parts[2];
          ports = parts.length > 3 ? parts[3] : '';
        }

        if (status.toLowerCase().startsWith('up') ||
            status.toLowerCase().contains('running')) {
          state = 'running';
        } else if (status.toLowerCase().startsWith('exited') ||
            status.toLowerCase().contains('stop')) {
          state = 'exited';
        }

        items.add(
          ContainerItem(
            name: name,
            service: service,
            state: state,
            status: status,
            ports: ports,
          ),
        );
      }
    }
    return items;
  }
}
