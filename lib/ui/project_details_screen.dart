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

      if (result.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Comando "$label" ejecutado con éxito.'),
            backgroundColor: const Color(0xFF00E676),
            duration: const Duration(seconds: 4),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al ejecutar "$label". Ver detalles en la ventana emergente.'),
            backgroundColor: Theme.of(context).colorScheme.error,
            duration: const Duration(seconds: 4),
          ),
        );
        _showErrorDialog(label, result);
      }

      // Después de cualquier acción sobre el ciclo de vida, refrescamos `ps`
      await _refreshPs();
    }
  }

  void _showErrorDialog(String label, ComposeResult result) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1414),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Colors.redAccent, width: 1.5),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: Colors.redAccent,
                size: 26,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Error en "$label"',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Código de salida: ${result.exitCode}',
                    style: TextStyle(
                      color: Colors.redAccent[100],
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 580,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Detalle del fallo capturado en stderr/stdout:',
                style: TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 260),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F0909),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.redAccent.withValues(alpha: 0.35),
                  ),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    result.errorMessage,
                    style: const TextStyle(
                      color: Color(0xFFFFB4AB),
                      fontFamily: 'monospace',
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(Icons.info_outline, size: 16, color: Colors.grey[400]),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Sugerencia: Puedes ver la salida nativa completa en el panel inferior de la ventana principal.',
                      style: TextStyle(
                        color: Colors.grey[400],
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () {
              Navigator.of(context).pop();
              setState(() => _showRawOutput = true);
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.redAccent[100],
              side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.5)),
            ),
            child: const Text('Ver Consola Nativa'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.black,
            ),
            child: const Text(
              'Entendido',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showLogsModal(BuildContext context, ContainerItem item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ContainerLogsModal(
        project: widget.project,
        containerItem: item,
        runnerService: _runnerService,
      ),
    );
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
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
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
            ],
          ),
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
          // Indicador si hay un comando en ejecución
          if (_isRunningCommand)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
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
            ),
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
                const SizedBox(width: 16),
                // Botón de Ver Logs por Contenedor
                FilledButton.tonalIcon(
                  onPressed: () => _showLogsModal(context, item),
                  icon: const Icon(
                    Icons.receipt_long_rounded,
                    size: 16,
                    color: Colors.cyanAccent,
                  ),
                  label: const Text(
                    'Logs',
                    style: TextStyle(
                      color: Colors.cyanAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.cyanAccent.withValues(alpha: 0.12),
                    side: BorderSide(
                      color: Colors.cyanAccent.withValues(alpha: 0.4),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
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
                        _lastResult!.success
                            ? 'Éxito (0)'
                            : 'Error (${_lastResult!.exitCode})',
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

class ContainerLogsModal extends StatefulWidget {
  final Project project;
  final ContainerItem containerItem;
  final ComposeRunnerService runnerService;

  const ContainerLogsModal({
    super.key,
    required this.project,
    required this.containerItem,
    required this.runnerService,
  });

  @override
  State<ContainerLogsModal> createState() => _ContainerLogsModalState();
}

class _ContainerLogsModalState extends State<ContainerLogsModal> {
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = true;
  String _logsText = '';
  bool _autoScroll = true;

  @override
  void initState() {
    super.initState();
    _fetchLogs();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchLogs() async {
    setState(() => _isLoading = true);

    // Si el servicio está disponible lo usamos para `--tail 200 <service>`, si no, el nombre del contenedor
    final serviceOrContainer =
        widget.containerItem.service != 'N/A' &&
                widget.containerItem.service.isNotEmpty &&
                widget.containerItem.service != 'servicio' &&
                widget.containerItem.service != 'unknown'
            ? widget.containerItem.service
            : widget.containerItem.name;

    final result = await widget.runnerService.logs(
      widget.project,
      serviceOrContainer,
    );

    if (mounted) {
      setState(() {
        if (result.success) {
          _logsText = result.stdout.trim().isNotEmpty
              ? result.stdout
              : (result.stderr.trim().isNotEmpty
                  ? result.stderr
                  : 'Sin registros disponibles para $serviceOrContainer.');
        } else {
          _logsText =
              'Error al obtener logs (código ${result.exitCode}):\n\n${result.errorMessage}\n\n=== STDERR ===\n${result.stderr}';
        }
        _isLoading = false;
      });

      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    if (!_autoScroll) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      height: screenHeight * 0.86,
      decoration: const BoxDecoration(
        color: Color(0xFF161616),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 20,
            offset: Offset(0, -5),
          ),
        ],
      ),
      child: Column(
        children: [
          // Drag indicator bar
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 12),
          // Header del Modal de Logs
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.terminal_rounded,
                    color: Colors.cyanAccent,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          Text(
                            'Logs: ${widget.containerItem.name}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.cyanAccent.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: Colors.cyanAccent.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Text(
                              'Servicio: ${widget.containerItem.service}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.cyanAccent,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Últimas 200 líneas (compose logs --tail 200)',
                        style: TextStyle(fontSize: 12, color: Colors.grey[400]),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    // Checkbox para Auto-Scroll
                    Tooltip(
                      message: 'Desplazamiento automático a los logs más recientes',
                      child: InkWell(
                        onTap: () => setState(() {
                          _autoScroll = !_autoScroll;
                          if (_autoScroll) _scrollToBottom();
                        }),
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _autoScroll
                                    ? Icons.vertical_align_bottom_rounded
                                    : Icons.vertical_align_center_rounded,
                                size: 16,
                                color: _autoScroll
                                    ? Colors.cyanAccent
                                    : Colors.grey[500],
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Auto-Scroll',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _autoScroll
                                      ? Colors.cyanAccent
                                      : Colors.grey[500],
                                  fontWeight: _autoScroll
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Botón para refrescar logs
                    FilledButton.icon(
                      onPressed: _isLoading ? null : _fetchLogs,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text(
                        'Refrescar',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.cyanAccent,
                        foregroundColor: Colors.black,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                      tooltip: 'Cerrar ventana de logs',
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Colors.white12),
          // Contenedor oscuro simulando terminal
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFF0A0A0A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.6),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Cabecera superior de la consola modal
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      color: const Color(0xFF121212),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Color(0xFFFF5F56),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Color(0xFFFFBD2E),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Color(0xFF27C93F),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              'bash - ${widget.project.engine} compose logs --tail 200 ${widget.containerItem.service}',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: Colors.grey[500],
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Colors.white10),
                    // Cuerpo de la terminal con texto monoespaciado
                    Expanded(
                      child: _isLoading
                          ? const Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  CircularProgressIndicator(
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.cyanAccent,
                                    ),
                                  ),
                                  SizedBox(height: 16),
                                  Text(
                                    'Consultando registros del contenedor (tail 200)...',
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Scrollbar(
                              controller: _scrollController,
                              thumbVisibility: true,
                              child: SingleChildScrollView(
                                controller: _scrollController,
                                padding: const EdgeInsets.all(16),
                                child: SelectableText(
                                  _logsText,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 13,
                                    color: Color(0xFFE0E0E0),
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

