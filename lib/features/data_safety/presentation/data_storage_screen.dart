import '../../../shared/widgets/dt_load_error.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_controller.dart';
import '../../../app/theme/dt_tokens.dart';
import '../../../core/product_identity.dart';
import '../../../shared/widgets/dt_category_icon.dart';
import '../../../shared/widgets/dt_section_header.dart';
import '../domain/data_safety_service.dart';
import 'restore_backup_flow.dart';

class DataStorageScreen extends StatefulWidget {
  const DataStorageScreen({super.key});

  @override
  State<DataStorageScreen> createState() => _DataStorageScreenState();
}

class _DataStorageScreenState extends State<DataStorageScreen> {
  Future<DataStorageSummary>? _summaryFuture;
  Future<PreRestoreSnapshot?>? _undoFuture;
  String? _busyAction;

  bool get _isBusy => _busyAction != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _summaryFuture ??= _loadSummary();
    _undoFuture ??= _loadUndo();
  }

  Future<PreRestoreSnapshot?> _loadUndo() async {
    try {
      return await context.read<DriveTrackerController>().undoableRestore();
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final summaryFuture = _summaryFuture;
    return Scaffold(
      appBar: AppBar(title: const Text('Data & Storage')),
      body: SafeArea(
        child: FutureBuilder<DataStorageSummary>(
          future: summaryFuture,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: DTLoadError(
                  message: 'Could not load storage information.',
                  onRetry: () => setState(() {
                    _summaryFuture = _loadSummary();
                  }),
                ),
              );
            }
            final summary = snapshot.data;
            if (summary == null) {
              return const Center(child: CircularProgressIndicator());
            }
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                key: const Key('dataStorageLoaded'),
                padding: const EdgeInsets.fromLTRB(
                  DTSpacing.lg,
                  DTSpacing.lg,
                  DTSpacing.lg,
                  DTSpacing.xxxl,
                ),
                children: [
                  const DTSectionHeader(title: 'Backup'),
                  _ActionPanel(
                    icon: Icons.backup_outlined,
                    title: 'Save backup',
                    body: 'Create a portable .dtbackup file containing your local database and managed attachments.',
                    action: FilledButton.icon(
                      key: const Key('dataStorageBackupButton'),
                      onPressed: _isBusy ? null : _createBackup,
                      icon: _actionIcon('backup'),
                      label: Text(
                        _busyAction == 'backup' ? 'Saving...' : 'Save backup',
                      ),
                    ),
                  ),
                  const SizedBox(height: DTSpacing.md),
                  _ActionPanel(
                    icon: Icons.restore_rounded,
                    title: 'Restore',
                    body:
                        'Choose a ${ProductIdentity.name} backup, review its contents, then replace the local data on this device.',
                    action: OutlinedButton.icon(
                      key: const Key('dataStorageRestoreButton'),
                      onPressed: _isBusy ? null : _pickRestoreBackup,
                      icon: _actionIcon('restore'),
                      label: Text(
                        _busyAction == 'restore'
                            ? 'Restoring...'
                            : 'Restore from backup',
                      ),
                    ),
                  ),
                  FutureBuilder<PreRestoreSnapshot?>(
                    future: _undoFuture,
                    builder: (context, undo) {
                      final snapshot = undo.data;
                      if (snapshot == null) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: DTSpacing.md),
                        child: _ActionPanel(
                          icon: Icons.undo_rounded,
                          title: 'Undo restore',
                          body:
                              'Put back the data you had before the last restore. '
                              'Available until ${_formatDate(snapshot.availableUntilUtc)}.',
                          action: OutlinedButton.icon(
                            key: const Key('dataStorageUndoRestoreButton'),
                            onPressed: _isBusy ? null : _undoRestore,
                            icon: _actionIcon('undo'),
                            label: Text(
                              _busyAction == 'undo'
                                  ? 'Undoing...'
                                  : 'Undo restore',
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: DTSpacing.xl),
                  const DTSectionHeader(title: 'Export'),
                  _ActionPanel(
                    icon: Icons.table_chart_outlined,
                    title: 'CSV export',
                    body: 'Save a ZIP of CSV files for spreadsheet review. This does not replace backups.',
                    action: OutlinedButton.icon(
                      key: const Key('dataStorageExportCsvButton'),
                      onPressed: _isBusy ? null : _exportCsv,
                      icon: _actionIcon('export'),
                      label: Text(
                        _busyAction == 'export' ? 'Exporting...' : 'Export CSV',
                      ),
                    ),
                  ),
                  const SizedBox(height: DTSpacing.xl),
                  const DTSectionHeader(title: 'Storage'),
                  _StorageRows(summary: summary),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _actionIcon(String action) {
    if (_busyAction == action) {
      return const SizedBox.square(
        dimension: 18,
        child: CircularProgressIndicator(strokeWidth: 2.2),
      );
    }
    return switch (action) {
      'backup' => const Icon(Icons.save_alt_rounded),
      'restore' => const Icon(Icons.folder_open_rounded),
      'undo' => const Icon(Icons.undo_rounded),
      _ => const Icon(Icons.file_download_outlined),
    };
  }

  Future<DataStorageSummary> _loadSummary() {
    return context.read<DriveTrackerController>().dataStorageSummary();
  }

  Future<void> _refresh() async {
    final future = _loadSummary();
    setState(() {
      _summaryFuture = future;
    });
    try {
      await future;
    } catch (_) {
      /* The local FutureBuilder exposes Retry. */
    }
  }

  Future<void> _createBackup() {
    return _run('backup', () async {
      final result = await context
          .read<DriveTrackerController>()
          .createAndSaveBackup();
      if (!mounted) {
        return;
      }
      _showSnack(
        result.saved
            ? 'Backup saved${_displayName(result.displayName)}.'
            : 'Backup cancelled.',
      );
      await _refresh();
    });
  }

  Future<void> _exportCsv() {
    return _run('export', () async {
      final result = await context
          .read<DriveTrackerController>()
          .createAndSaveCsvExport();
      if (!mounted) {
        return;
      }
      _showSnack(
        result.saved
            ? 'CSV export saved${_displayName(result.displayName)}.'
            : 'CSV export cancelled.',
      );
    });
  }

  Future<void> _pickRestoreBackup() {
    return _run('restore', () async {
      final result = await runRestoreBackupFlow(context);
      if (!mounted) {
        return;
      }
      if (result == RestoreBackupFlowResult.cancelled) {
        if (mounted) {
          _showSnack('Restore cancelled.');
        }
        return;
      }
      if (result == RestoreBackupFlowResult.confirmationCancelled) {
        return;
      }
      _finishAtHome('Restore complete. You can undo it from Data & Storage.');
    });
  }

  Future<void> _undoRestore() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('undoRestoreConfirmDialog'),
        title: const Text('Undo restore?'),
        content: const Text(
          'Your data goes back to how it was just before the last restore. '
          'Anything added or changed since then will be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirmUndoRestoreButton'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Undo restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run('undo', () async {
      await context.read<DriveTrackerController>().undoLastRestore();
      if (!mounted) return;
      _finishAtHome('Restore undone. Your previous data is back.');
    });
  }

  /// After a restore or undo, navigation restarts at Home.
  void _finishAtHome(String message) {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    messenger.showSnackBar(SnackBar(content: Text(message)));
    if (navigator.canPop()) {
      navigator.popUntil((route) => route.isFirst);
    } else {
      setState(() {
        _summaryFuture = _loadSummary();
        _undoFuture = _loadUndo();
      });
    }
  }

  String _formatDate(DateTime value) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final local = value.toLocal();
    return '${local.day} ${months[local.month - 1]} ${local.year}';
  }

  Future<void> _run(String action, Future<void> Function() operation) async {
    setState(() {
      _busyAction = action;
    });
    try {
      await operation();
    } on DataSafetyException catch (error) {
      if (mounted) {
        _showSnack(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showSnack('Data operation failed. Your existing data was kept.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _busyAction = null;
        });
      }
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _displayName(String? name) {
    if (name == null || name.trim().isEmpty) {
      return '';
    }
    return ' as $name';
  }
}

class _ActionPanel extends StatelessWidget {
  const _ActionPanel({
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerHighest.withValues(alpha: 0.42),
      borderRadius: DTRadii.cardRadius,
      child: Padding(
        padding: const EdgeInsets.all(DTSpacing.md),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 420;
            final content = [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(DTRadii.card),
                ),
                child: Icon(icon, color: colors.onPrimaryContainer),
              ),
              const SizedBox(width: DTSpacing.md, height: DTSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: DTSpacing.xs),
                    Text(
                      body,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ];
            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: content,
                  ),
                  const SizedBox(height: DTSpacing.md),
                  action,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ...content,
                const SizedBox(width: DTSpacing.md),
                Flexible(
                  child: Align(alignment: Alignment.centerRight, child: action),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StorageRows extends StatelessWidget {
  const _StorageRows({required this.summary});

  final DataStorageSummary summary;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _StorageRow(
          icon: Icons.storage_rounded,
          label: 'Database',
          value: _formatBytes(summary.databaseBytes),
        ),
        const SizedBox(height: DTSpacing.sm),
        _StorageRow(
          icon: Icons.attachment_rounded,
          label: 'Attachments',
          value:
              '${summary.attachmentCount} / ${_formatBytes(summary.attachmentBytes)}',
        ),
        const SizedBox(height: DTSpacing.sm),
        _StorageRow(
          icon: Icons.inventory_2_outlined,
          label: 'Total local data',
          value: _formatBytes(summary.totalBytes),
        ),
        const SizedBox(height: DTSpacing.sm),
        _StorageRow(
          icon: Icons.schema_outlined,
          label: 'Schema version',
          value: '${summary.schemaVersion}',
        ),
        const SizedBox(height: DTSpacing.sm),
        _StorageRow(
          icon: Icons.verified_user_outlined,
          label: 'Backup format',
          value: '${summary.backupFormatVersion}',
        ),
      ],
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }
    final kib = bytes / 1024;
    if (kib < 1024) {
      return '${kib.toStringAsFixed(kib >= 10 ? 0 : 1)} KB';
    }
    final mib = kib / 1024;
    return '${mib.toStringAsFixed(mib >= 10 ? 1 : 2)} MB';
  }
}

class _StorageRow extends StatelessWidget {
  const _StorageRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerHighest.withValues(alpha: 0.38),
      borderRadius: DTRadii.cardRadius,
      child: Padding(
        padding: const EdgeInsets.all(DTSpacing.md),
        child: Row(
          children: [
            DTCategoryIcon(
              icon: icon,
              color: DTAccents.storage(context),
              size: 38,
              iconSize: DTIconSizes.sm,
            ),
            const SizedBox(width: DTSpacing.md),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: DTSpacing.sm),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  value,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
