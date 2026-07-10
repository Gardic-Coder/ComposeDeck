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
    final raw = stderr.trim().isNotEmpty ? stderr.trim() : stdout.trim();
    if (raw.isEmpty) {
      return 'El comando falló con código de salida $exitCode.';
    }
    return _cleanErrorString(raw);
  }

  static String _cleanErrorString(String raw) {
    // 1. Eliminar códigos de escape ANSI de colores y control de terminal
    final ansiRegex = RegExp(r'\x1B(?:[@-Z\\-_]|\[[0-?]*[ -/]*[@-~])');
    String clean = raw.replaceAll(ansiRegex, '').trim();

    // 2. Dividir por líneas para filtrar ruido típico de Docker/Podman
    final lines = clean.split('\n');
    final relevantLines = <String>[];

    for (var line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      // Omitir barras y spinners de progreso: '[+] Running 0/1', '[+] Building', etc.
      if (trimmed.startsWith('[+]') || trimmed.startsWith('|-')) continue;
      if (RegExp(r'^\d+/\d+[\s\w-]+$').hasMatch(trimmed)) continue;
      // Omitir warnings no críticos si hay otras líneas de error
      if (trimmed.startsWith('WARN[') && lines.length > 2) continue;

      relevantLines.add(trimmed);
    }

    if (relevantLines.isEmpty) {
      return clean.isNotEmpty ? clean : 'Error desconocido al ejecutar comando.';
    }

    // 3. Destacar y reformatear errores comunes (puertos en uso, permisos, demonio)
    for (var line in relevantLines) {
      if (line.contains('Error response from daemon:')) {
        final idx = line.indexOf('Error response from daemon:');
        return line.substring(idx).trim();
      }
      if (line.toLowerCase().contains('address already in use') ||
          line.toLowerCase().contains('bind: address already in use')) {
        return 'Conflicto de puertos: uno de los puertos especificados ya está en uso en el host.\n($line)';
      }
      if (line.toLowerCase().contains('permission denied')) {
        return 'Permiso denegado al interactuar con el demonio de contenedores:\n$line';
      }
      if (line.toLowerCase().contains('cannot connect to the docker daemon') ||
          line.toLowerCase().contains('is the docker daemon running')) {
        return 'El demonio de Docker/Podman no está en ejecución o no es accesible.\n($line)';
      }
    }

    // 4. Si hay muchas líneas, limitamos para mantener una visualización limpia en UI
    if (relevantLines.length > 8) {
      return '${relevantLines.sublist(0, 8).join('\n')}\n... (${relevantLines.length - 8} líneas adicionales ocultas)';
    }
    return relevantLines.join('\n');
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
      return ComposeResult(
        exitCode: e.errorCode,
        stdout: '',
        stderr:
            'Error al ejecutar "$executable": ${e.message}\nAsegúrate de que $executable esté instalado y accesible en el PATH del sistema o que su demonio esté activo.',
        success: false,
      );
    } on FileSystemException catch (e) {
      return ComposeResult(
        exitCode: -1,
        stdout: '',
        stderr:
            'Error del sistema de archivos al acceder a ${e.path ?? project.path}:\n${e.message}',
        success: false,
      );
    } catch (e) {
      return ComposeResult(
        exitCode: -1,
        stdout: '',
        stderr: 'Error inesperado en la ejecución del comando: $e',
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

  Future<ComposeResult> logs(Project project, String serviceName) async {
    final args = ['logs', '--tail', '200'];
    if (serviceName.trim().isNotEmpty) {
      args.add(serviceName.trim());
    }
    return _runComposeCommand(project, args);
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
        // Si falla el parseo JSON caemos en el parseo por defecto de texto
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
    
    String service = map['Service']?.toString() ?? map['service']?.toString() ?? '';
    if (service.isEmpty || service == 'N/A') {
      final labels = map['Labels'] ?? map['labels'];
      if (labels is Map) {
        service = labels['com.docker.compose.service']?.toString() ?? '';
      } else if (labels is String) {
        final match = RegExp(r'com\.docker\.compose\.service=([^,\s]+)').firstMatch(labels);
        if (match != null) service = match.group(1) ?? '';
      }
    }
    if (service.isEmpty || service == 'N/A' || service == 'servicio') {
      service = _extractServiceFromName(name);
    }

    final state = map['State']?.toString() ?? map['state']?.toString() ?? 'unknown';
    final status = map['Status']?.toString() ?? map['status']?.toString() ?? '';
    
    String ports = map['Ports']?.toString() ?? map['ports']?.toString() ?? '';
    if (ports.isEmpty) {
      final publishers = map['Publishers'] ?? map['publishers'];
      if (publishers is List) {
        final portStrings = <String>[];
        for (final pub in publishers) {
          if (pub is Map) {
            final url = pub['URL'] ?? '0.0.0.0';
            final target = pub['TargetPort'] ?? '';
            final published = pub['PublishedPort'] ?? '';
            final proto = pub['Protocol'] ?? 'tcp';
            if (published.toString().isNotEmpty) {
              portStrings.add('$url:$published->$target/$proto');
            } else if (target.toString().isNotEmpty) {
              portStrings.add('$target/$proto');
            }
          }
        }
        ports = portStrings.join(', ');
      }
    }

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

    int idxName = -1;
    int idxImage = -1;
    int idxCommand = -1;
    int idxService = -1;
    int idxCreated = -1;
    int idxStatus = -1;
    int idxPorts = -1;

    bool headersFound = false;

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('----------')) continue;

      if (!headersFound && (trimmed.startsWith('NAME') || trimmed.startsWith('CONTAINER ID'))) {
        headersFound = true;
        idxName = line.indexOf('NAME');
        if (idxName == -1) idxName = line.indexOf('CONTAINER ID');
        idxImage = line.indexOf('IMAGE');
        idxCommand = line.indexOf('COMMAND');
        idxService = line.indexOf('SERVICE');
        idxCreated = line.indexOf('CREATED');
        idxStatus = line.indexOf('STATUS');
        idxPorts = line.indexOf('PORTS');
        continue;
      }

      if (trimmed.startsWith('NAME') || trimmed.startsWith('CONTAINER ID')) continue;

      String name = 'N/A';
      String service = 'servicio';
      String status = '';
      String state = 'unknown';
      String ports = '';

      if (headersFound && idxName != -1) {
        int endName = _nextValidIdx([idxImage, idxCommand, idxService, idxCreated, idxStatus, idxPorts], idxName, line.length);
        name = _safeSubstring(line, idxName, endName).trim();

        if (idxService != -1) {
          int endService = _nextValidIdx([idxCreated, idxStatus, idxPorts], idxService, line.length);
          service = _safeSubstring(line, idxService, endService).trim();
        }

        if (idxStatus != -1) {
          int endStatus = _nextValidIdx([idxPorts], idxStatus, line.length);
          status = _safeSubstring(line, idxStatus, endStatus).trim();
        }

        if (idxPorts != -1) {
          ports = _safeSubstring(line, idxPorts, line.length).trim();
        }
      } else {
        // Fallback robusto por división de espacios si no coincidieron los encabezados
        final parts = trimmed.split(RegExp(r'\s{2,}')).map((e) => e.trim()).toList();
        if (parts.isNotEmpty) name = parts[0];
        if (parts.length >= 6) {
          service = parts[3];
          status = parts[5];
          ports = parts.length > 6 ? parts[6] : '';
        } else if (parts.length >= 4) {
          service = parts[1];
          status = parts[2];
          ports = parts.length > 3 ? parts[3] : '';
        }
      }

      // Limpiar y verificar si la columna capturó algo inválido
      if (service.isEmpty ||
          service == 'servicio' ||
          service == 'unknown' ||
          service.startsWith('"') ||
          service.contains('ago') ||
          service.contains('Up ') ||
          service.contains('Exited ')) {
        service = _extractServiceFromName(name);
      }

      if (status.toLowerCase().startsWith('up') || status.toLowerCase().contains('running')) {
        state = 'running';
      } else if (status.toLowerCase().startsWith('exited') || status.toLowerCase().contains('stop')) {
        state = 'exited';
      }

      if (name != 'N/A' && name.isNotEmpty) {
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

  int _nextValidIdx(List<int> candidates, int currentIdx, int maxLen) {
    int next = maxLen;
    for (final idx in candidates) {
      if (idx > currentIdx && idx < next) {
        next = idx;
      }
    }
    return next;
  }

  String _safeSubstring(String str, int start, int end) {
    if (start < 0 || start >= str.length) return '';
    if (end > str.length) end = str.length;
    if (start >= end) return '';
    return str.substring(start, end);
  }

  String _extractServiceFromName(String containerName) {
    String cleanName = containerName.trim();
    if (cleanName.startsWith('/')) cleanName = cleanName.substring(1);
    final replicaRegex = RegExp(r'[-_]\d+$');
    if (replicaRegex.hasMatch(cleanName)) {
      cleanName = cleanName.replaceAll(replicaRegex, '');
    }
    if (cleanName.contains('-')) {
      final parts = cleanName.split('-');
      if (parts.length > 1) return parts.sublist(1).join('-');
    } else if (cleanName.contains('_')) {
      final parts = cleanName.split('_');
      if (parts.length > 1) return parts.sublist(1).join('_');
    }
    return cleanName.isNotEmpty ? cleanName : containerName;
  }
}

