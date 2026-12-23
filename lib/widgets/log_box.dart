import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:jel_music/controllers/log_box_controller.dart';
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/helpers/localisation.dart';
import 'package:jel_music/helpers/log_formatter.dart';
import 'package:jel_music/models/log.dart';
import 'package:share_plus/share_plus.dart';

class LogBox extends StatefulWidget {
  const LogBox({super.key});

  @override
  State<LogBox> createState() => _LogBoxState();
}

enum SortOptions { all, error, log }

class _LogBoxState extends State<LogBox> {
  var controller = GetIt.instance<LogBoxController>();
  var logger = GetIt.instance<LogHandler>();
  SortOptions sortOptionsView = SortOptions.all;
  final _scrollController = ScrollController();
  late Future<List<LogModel>> logModelFuture;
  List<LogModel> logModelList = [];
  List<LogModel> filteredModelList = [];
  bool _exporting = false;

  void _sortList(SortOptions sort) {
    setState(() {
      if (sort == SortOptions.all) {
        logModelFuture = controller.onInit();
      } else if (sort == SortOptions.error) {
        logModelFuture = controller.filterByErrors();
      } else {
        logModelFuture = controller.filterByLogs();
      }
    });
  }

  Future<void> clearLog() async {
    await controller.clearLogs();
    if (!mounted) return;
    _sortList(sortOptionsView);
  }

  Future<void> _exportLogs() async {
    if (_exporting) return;
    setState(() {
      _exporting = true;
    });
    try {
      final logs = await controller.onInit();
      if (logs.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('log_box_export_empty'.localise())),
          );
        }
        return;
      }

      final file = await logger.exportLogsToFile(logs: logs);
      try {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: 'text/plain')],
            subject: 'PanAudio logs',
            text: 'PanAudio error log',
          ),
        );
      } catch (e, st) {
        await logger.logError(
          summary: "Couldn't open the share sheet for the log file",
          error: e,
          stackTrace: st,
          source: 'LogBox.export',
          context: {'path': file.path},
        );
        await Clipboard.setData(ClipboardData(text: file.path));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${'log_box_export_saved'.localise()}: ${file.path}',
              ),
            ),
          );
        }
      }
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't export the log file",
        error: e,
        stackTrace: st,
        source: 'LogBox.export',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('log_box_export_failed'.localise())),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _exporting = false;
        });
      }
    }
  }

  Color getColour(LogModel model) {
    if (model.logType == LogTypes.error) {
      return Colors.red;
    } else if (model.logType == LogTypes.warning) {
      return Colors.orange;
    } else if (model.logType == LogTypes.log) {
      return Colors.blueGrey;
    }
    return Colors.grey;
  }

  IconData getIcon(LogModel model) {
    if (model.logType == LogTypes.error) {
      return Icons.error_outline;
    } else if (model.logType == LogTypes.warning) {
      return Icons.warning_amber_rounded;
    }
    return Icons.info_outline;
  }

  String _subtitle(LogModel model) {
    final timestamp = model.logDateTime == null
        ? ''
        : LogFormatter.formatTimestamp(model.logDateTime!);
    final source = model.logSource?.trim() ?? '';
    if (timestamp.isEmpty) return source;
    if (source.isEmpty) return timestamp;
    return '$timestamp  •  $source';
  }

  String? _prettyContext(String? context) {
    if (context == null || context.trim().isEmpty) return null;
    try {
      return const JsonEncoder.withIndent('  ').convert(jsonDecode(context));
    } catch (_) {
      return context;
    }
  }

  Widget _detailSection(String title, String? value) {
    if (value == null || value.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Theme.of(context).canvasColor,
              borderRadius: BorderRadius.circular(6),
            ),
            child: SelectableText(
              value,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogItem(LogModel model) {
    final colour = getColour(model);
    final details = model.logDetails?.trim();
    final contextText = _prettyContext(model.logContext)?.trim();
    final stackTrace = model.logStackTrace?.trim();
    final hasDetails = (details != null && details.isNotEmpty) ||
        (contextText != null && contextText.isNotEmpty) ||
        (stackTrace != null && stackTrace.isNotEmpty);

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: colour.withOpacity(0.12),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          leading: Icon(getIcon(model), color: colour),
          title: Text(
            model.logMessage ?? '',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          subtitle: Text(
            _subtitle(model),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          children: [
            if (!hasDetails)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'log_box_no_details'.localise(),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (details != null && details.isNotEmpty)
              _detailSection('log_box_details'.localise(), details),
            if (contextText != null && contextText.isNotEmpty)
              _detailSection('log_box_context'.localise(), contextText),
            if (stackTrace != null && stackTrace.isNotEmpty)
              _detailSection('log_box_stack_trace'.localise(), stackTrace),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    logModelFuture = controller.onInit();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: Text('log_box_title'.localise(),
              style: Theme.of(context).textTheme.bodyLarge),
          actions: [
            IconButton(
              tooltip: 'log_box_export'.localise(),
              icon: _exporting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.share),
              onPressed: _exporting ? null : _exportLogs,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 15, 0),
              child: IconButton(
                icon: const Icon(Icons.delete_forever),
                onPressed: clearLog,
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            SegmentedButton<SortOptions>(
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.all<Color>(
                    Theme.of(context).canvasColor),
              ),
              segments: <ButtonSegment<SortOptions>>[
                ButtonSegment<SortOptions>(
                  value: SortOptions.all,
                  label: Text('log_box_all'.localise(),
                      style: Theme.of(context).textTheme.bodySmall),
                  icon: const Icon(Icons.warning),
                ),
                ButtonSegment<SortOptions>(
                  value: SortOptions.error,
                  label: Text('log_box_error'.localise(),
                      style: Theme.of(context).textTheme.bodyMedium),
                  icon: const Icon(Icons.error),
                ),
                ButtonSegment<SortOptions>(
                  value: SortOptions.log,
                  label: Text('log_box_logs'.localise(),
                      style: Theme.of(context).textTheme.bodySmall),
                  icon: const Icon(Icons.note),
                ),
              ],
              selected: <SortOptions>{sortOptionsView},
              onSelectionChanged: (Set<SortOptions> newSelection) {
                sortOptionsView = newSelection.first;
                _sortList(sortOptionsView);
              },
            ),
            Expanded(
              child: FutureBuilder<List<LogModel>>(
                future: logModelFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                        // child: CircularProgressIndicator(),
                        );
                  } else if (snapshot.hasError) {
                    return Center(
                      child: Text('Error: ${snapshot.error}'),
                    );
                  } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
                    return Center(
                      child: Text('no_data_error'.localise()),
                    );
                  } else {
                    logModelList = snapshot.data!;
                    filteredModelList = logModelList.toList();
                    return ListView.builder(
                      controller: _scrollController,
                      itemCount: filteredModelList.length,
                      padding: const EdgeInsets.only(bottom: 16),
                      itemBuilder: (context, index) {
                        return _buildLogItem(filteredModelList[index]);
                      },
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
