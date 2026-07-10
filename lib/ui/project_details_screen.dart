import 'package:flutter/material.dart';
import '../core/compose_runner_service.dart';
import '../models/project.dart';

class ProjectDetailsScreen extends StatefulWidget {
  final Project project;

  const ProjectDetailsScreen({super.key, required this.project});

  @override
  State<ProjectDetailsScreen> createState() => _ProjectDetailsScreenState();
}

class _ProjectDetailsScreenState extends State<ProjectDetailsScreen> {
  final ComposeRunnerService _runnerService = ComposeRunnerService();

  bool _isRunningCommand = false;
  String? _activeCommandName; // 'Up (-d)', 'Stop', 'Down'
  bool _isLoadingPs = true;
  List<ContainerItem> _containers = [];
  ComposeResult? _lastResult;
  bool _showRawOutput = false;

  @override
  void initState() {
    super.initState();
    _refreshPs();
  }

  Future<void> _refreshPs() async {
    setState(() => _isLoadingPs = true);
    final res = await _runnerService.ps(widget.project);
    if (mounted) {
      setState(() {
        _containers = res.containers;
        _lastResult = res.rawResult;
        _isLoadingPs = false;
      });
    }
  }

  Future<void> _runCommand(
    String label,
    Future<ComposeResult> Function() action,
  ) async {
    if (_isRunningCommand) return;

    setState(() {
      _isRunningCommand = true;
      _activeCommandName = label;
    });

    final result = await action();

    if (mounted) {
      setState(() {
        _lastResult = result;
        _isRunningCommand = false;
        _activeCommandName = null;
        // Si falló, expandimos la salida de consola para que el desarrollador vea el error
        if (!result.success) {
          _showRawOutput = true;
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.success
                ? 'Comando "$label" ejecutado con éxito.'
                : 'Error en "$label": ${result.errorMessage}',
          ),
          backgroundColor: result.success
              ? const Color(0xFF00E676)
              : Theme.of(context).colorScheme.error,
          duration: const Duration(seconds: 4),
        ),
      );

      // Después de cualquier acción sobre el ciclo de vida, refrescamos `ps`
      await _refreshPs();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDocker = widget.project.engine.toLowerCase() == 'docker';

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text(
              widget.project.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: 12),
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
                    widget.project.engine.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isDocker ? Colors.blueAccent : Colors.purpleAccent,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: (_isLoadingPs || _isRunningCommand) ? null : _refreshPs,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refrescar estado (ps)',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // 1. Action Bar superior (Up, Stop, Down)
          _buildActionBar(),
          const Divider(height: 1, color: Colors.white12),

          // 2. Sección de Contenedores y Estado (ps)
          Expanded(
            child: _isLoadingPs
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text('Consultando estado de contenedores (ps)...'),
                      ],
                    ),
                  )
                : _containers.isEmpty
                    ? _buildEmptyContainersState()
                    : _buildContainersList(),
          ),

          // 3. Sección de Salida de Consola (Logs / Raw stdout / stderr)
          _buildRawOutputSection(),
        ],
      ),
    );
  }

  Widget _buildActionBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      child: Row(
        children: [
          const Icon(Icons.terminal, color: Colors.cyanAccent, size: 20),
          const SizedBox(width: 8),
          Text(
            'Control de Ciclo de Vida:',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[300],
                ),
          ),
          const SizedBox(width: 16),
          // Botón Up (-d)
          _buildActionButton(
            label: 'Up (-d)',
            icon: Icons.play_arrow_rounded,
            color: const Color(0xFF00E676),
            isPrimary: true,
            onPressed: _isRunningCommand
                ? null
                : () => _runCommand('Up (-d)', () => _runnerService.up(widget.project)),
          ),
          const SizedBox(width: 12),
          // Botón Stop
          _buildActionButton(
            label: 'Stop',
            icon: Icons.stop_rounded,
            color: Colors.amberAccent,
            isPrimary: false,
            onPressed: _isRunningCommand
                ? null
                : () => _runCommand('Stop', () => _runnerService.stop(widget.project)),
          ),
          const SizedBox(width: 12),
          // Botón Down
          _buildActionButton(
            label: 'Down',
            icon: Icons.delete_sweep_rounded,
            color: Colors.redAccent,
            isPrimary: false,
            onPressed: _isRunningCommand
                ? null
                : () => _runCommand('Down', () => _runnerService.down(widget.project)),
          ),
          const Spacer(),
          // Indicador si hay un comando en ejecución
          if (_isRunningCommand) ...[
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Text(
              'Ejecutando $_activeCommandName...',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[400],
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required bool isPrimary,
    required VoidCallback? onPressed,
  }) {
    final isThisCommandRunning = _isRunningCommand && _activeCommandName == label;

    if (isPrimary) {
      return ElevatedButton.icon(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color.withValues(alpha: 0.15),
          foregroundColor: color,
          side: BorderSide(color: color.withValues(alpha: 0.6)),
          elevation: 0,
        ),
        icon: isThisCommandRunning
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              )
            : Icon(icon, size: 18),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
      );
    }

    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.5)),
      ),
      icon: isThisCommandRunning
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            )
          : Icon(icon, size: 18),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildEmptyContainersState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.dns_outlined, size: 64, color: Colors.grey[700]),
          const SizedBox(height: 16),
          Text(
            'No hay contenedores en ejecución (o levantados) para este proyecto',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.grey[400],
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Presiona "Up (-d)" para iniciar los servicios definidos en tu archivo de Compose.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.grey[600],
                ),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _isRunningCommand
                ? null
                : () => _runCommand('Up (-d)', () => _runnerService.up(widget.project)),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Iniciar Contenedores (Up -d)'),
          ),
        ],
      ),
    );
  }

  Widget _buildContainersList() {
    return ListView.separated(
      padding: const EdgeInsets.all(24),
      itemCount: _containers.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = _containers[index];
        final isUp = item.isRunning;

        return Card(
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: isUp
                  ? const Color(0xFF00E676).withValues(alpha: 0.3)
                  : Colors.white12,
              width: 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Indicador visual de estado del contenedor
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: isUp ? const Color(0xFF00E676) : Colors.redAccent,
                    shape: BoxShape.circle,
                    boxShadow: isUp
                        ? [
                            BoxShadow(
                              color: const Color(0xFF00E676).withValues(alpha: 0.5),
                              blurRadius: 6,
                            ),
                          ]
                        : null,
                  ),
                ),
                const SizedBox(width: 16),
                // Nombre del contenedor y servicio
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.grey[800],
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'Servicio: ${item.service}',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[300],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Estado textual
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.state.toUpperCase(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isUp ? const Color(0xFF00E676) : Colors.redAccent,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.status,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: Colors.grey[400],
                        ),
                      ),
                    ],
                  ),
                ),
                // Puertos
                Expanded(
                  flex: 3,
                  child: item.ports.isNotEmpty
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black26,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.swap_horiz,
                                size: 14,
                                color: Colors.cyanAccent,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  item.ports,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        )
                      : Text(
                          'Sin puertos mapeados',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[600],
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRawOutputSection() {
    final stdoutText = _lastResult?.stdout ?? '';
    final stderrText = _lastResult?.stderr ?? '';
    final hasOutput = stdoutText.isNotEmpty || stderrText.isNotEmpty;

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF141414),
        border: Border(top: BorderSide(color: Colors.white12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _showRawOutput = !_showRawOutput),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    _showRawOutput
                        ? Icons.keyboard_arrow_down
                        : Icons.keyboard_arrow_right,
                    color: Colors.grey,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Salida de Consola nativa (stdout / stderr)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const Spacer(),
                  if (_lastResult != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _lastResult!.success
                            ? const Color(0xFF00E676).withValues(alpha: 0.2)
                            : Colors.redAccent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        _lastResult!.success ? 'Éxito (0)' : 'Error (${_lastResult!.exitCode})',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: _lastResult!.success
                              ? const Color(0xFF00E676)
                              : Colors.redAccent,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_showRawOutput)
            Container(
              height: 180,
              padding: const EdgeInsets.all(16),
              color: const Color(0xFF0A0A0A),
              child: !hasOutput
                  ? Center(
                      child: Text(
                        'Aún no hay salida capturada para este proyecto.',
                        style: TextStyle(
                          color: Colors.grey[600],
                          fontFamily: 'monospace',
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      child: SelectableText.rich(
                        TextSpan(
                          children: [
                            if (stdoutText.isNotEmpty) ...[
                              const TextSpan(
                                text: '=== STDOUT ===\n',
                                style: TextStyle(
                                  color: Colors.cyanAccent,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              TextSpan(
                                text: '$stdoutText\n',
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ],
                            if (stderrText.isNotEmpty) ...[
                              const TextSpan(
                                text: '=== STDERR ===\n',
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              TextSpan(
                                text: '$stderrText\n',
                                style: const TextStyle(color: Colors.redAccent),
                              ),
                            ],
                          ],
                        ),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}
