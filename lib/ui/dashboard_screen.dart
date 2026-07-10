import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../core/compose_runner_service.dart';
import '../core/storage_service.dart';
import '../models/project.dart';
import 'project_details_screen.dart';

typedef ProjectStatusInfo = ({bool hasRunning, int runningCount, int totalCount});

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final StorageService _storageService = StorageService();
  final ComposeRunnerService _runnerService = ComposeRunnerService();
  List<Project> _projects = [];
  bool _isLoading = true;
  final Map<String, ProjectStatusInfo> _projectStatus = {};

  @override
  void initState() {
    super.initState();
    _loadProjects();
  }

  Future<void> _loadProjects() async {
    setState(() => _isLoading = true);
    final projects = await _storageService.loadProjects();
    if (mounted) {
      setState(() {
        _projects = projects;
        _isLoading = false;
      });
      _checkStatuses();
    }
  }

  Future<void> _checkStatuses() async {
    for (final project in _projects) {
      _runnerService.ps(project).then((res) {
        if (mounted) {
          final hasRunning = res.containers.any((c) => c.isRunning);
          final totalCount = res.containers.length;
          final runningCount = res.containers.where((c) => c.isRunning).length;
          setState(() {
            _projectStatus[project.id] = (
              hasRunning: hasRunning,
              runningCount: runningCount,
              totalCount: totalCount,
            );
          });
        }
      });
    }
  }

  Future<String?> _showEngineDialog() async {
    return showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.layers_outlined, color: Colors.cyanAccent),
              SizedBox(width: 12),
              Text('Seleccionar Motor'),
            ],
          ),
          content: const Text(
            '¿Con qué motor de contenedores deseas gestionar este archivo docker-compose.yml?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop('docker'),
              icon: const Icon(Icons.directions_boat),
              label: const Text('Docker'),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop('podman'),
              icon: const Icon(Icons.pets),
              label: const Text('Podman'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _addProject() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['yml', 'yaml'],
      );

      if (result != null && result.files.single.path != null) {
        final filePath = result.files.single.path!;
        if (!mounted) return;

        final selectedEngine = await _showEngineDialog();
        if (selectedEngine != null && mounted) {
          final project = Project.fromPath(
            path: filePath,
            engine: selectedEngine,
          );
          await _storageService.addProject(project);
          await _loadProjects();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al seleccionar el archivo: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  Future<void> _deleteProject(Project project) async {
    await _storageService.removeProject(project.id);
    await _loadProjects();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.dashboard_outlined, color: Colors.cyanAccent),
            SizedBox(width: 10),
            Text(
              'ComposeDeck',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _loadProjects,
            icon: const Icon(Icons.refresh),
            tooltip: 'Recargar lista y comprobar estados',
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addProject,
        icon: const Icon(Icons.add_circle_outline),
        label: const Text('Agregar Proyecto'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _projects.isEmpty
              ? _buildEmptyState()
              : _buildProjectsGrid(),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.folder_open_rounded,
            size: 72,
            color: Colors.grey[700],
          ),
          const SizedBox(height: 16),
          Text(
            'No hay proyectos en el Dashboard',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.grey[400],
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Presiona "Agregar Proyecto" para elegir tu primer docker-compose.yml',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey[600],
                ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: _addProject,
            icon: const Icon(Icons.add),
            label: const Text('Agregar Proyecto'),
          ),
        ],
      ),
    );
  }

  Widget _buildProjectsGrid() {
    return GridView.builder(
      padding: const EdgeInsets.all(24),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 380,
        mainAxisExtent: 160,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
      ),
      itemCount: _projects.length,
      itemBuilder: (context, index) {
        final project = _projects[index];
        return _buildProjectCard(project);
      },
    );
  }

  Widget _buildProjectCard(Project project) {
    final isDocker = project.engine.toLowerCase() == 'docker';
    final status = _projectStatus[project.id];
    final hasRunning = status?.hasRunning ?? false;
    final runningCount = status?.runningCount ?? 0;
    final totalCount = status?.totalCount ?? 0;

    return Card(
      elevation: hasRunning ? 5 : 2,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: hasRunning
              ? const Color(0xFF00E676).withValues(alpha: 0.6)
              : Colors.white12,
          width: hasRunning ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => ProjectDetailsScreen(project: project),
            ),
          );
          _checkStatuses();
        },
        child: Container(
          decoration: BoxDecoration(
            gradient: hasRunning
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      const Color(0xFF00E676).withValues(alpha: 0.08),
                      Colors.transparent,
                    ],
                  )
                : null,
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cabecera: Estado, Motor y Menú
              Row(
                children: [
                  // Indicador de estado dinámico
                  Tooltip(
                    message: status == null
                        ? 'Estado: Consultando contenedores...'
                        : (hasRunning
                            ? 'Estado: En ejecución ($runningCount/$totalCount servicios activos)'
                            : 'Estado: Detenido ($runningCount/$totalCount servicios activos)'),
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: status == null
                            ? Colors.grey[700]
                            : (hasRunning
                                ? const Color(0xFF00E676)
                                : Colors.grey[600]),
                        shape: BoxShape.circle,
                        boxShadow: hasRunning
                            ? [
                                BoxShadow(
                                  color: const Color(0xFF00E676).withValues(alpha: 0.6),
                                  blurRadius: 8,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Badge del motor
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDocker
                          ? Colors.blueAccent.withValues(alpha: 0.15)
                          : Colors.purpleAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isDocker
                            ? Colors.blueAccent.withValues(alpha: 0.5)
                            : Colors.purpleAccent.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isDocker ? Icons.directions_boat : Icons.pets,
                          size: 14,
                          color: isDocker ? Colors.blueAccent : Colors.purpleAccent,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          project.engine.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isDocker ? Colors.blueAccent : Colors.purpleAccent,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Badge de estado de ejecución si hay servicios activos
                  if (hasRunning) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00E676).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.5)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.check_circle_outline,
                            size: 13,
                            color: Color(0xFF00E676),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '$runningCount UP',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF00E676),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const Spacer(),
                  // Menú de opciones
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, size: 20, color: Colors.grey),
                    tooltip: 'Opciones',
                    onSelected: (value) {
                      if (value == 'delete') {
                        _deleteProject(project);
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: Colors.redAccent,
                            ),
                            SizedBox(width: 8),
                            Text('Eliminar del listado'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const Spacer(),
              // Nombre del proyecto
              Text(
                project.name,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              // Ruta absoluta al archivo .yml
              Text(
                project.path,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: Colors.grey[400],
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

