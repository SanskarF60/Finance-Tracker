import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/data/local/backup_service.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  List<BackupMetadata> _backups = const [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refreshList();
  }

  Future<void> _refreshList() async {
    setState(() => _loading = true);
    try {
      final items = await ref.read(backupServiceProvider).listLocalBackups();
      if (mounted) {
        setState(() {
          _backups = items;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> _createManualBackup() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(backupServiceProvider)
          .createLocalBackup(label: 'Manual backup');
      await _refreshList();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Local backup created.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Backup failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportBackup() async {
    final passwordController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Export Backup File'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Exported files leave the app sandbox and you control where they are stored. '
              'No automatic upload or cloud sync is performed.',
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Encryption Password (optional)',
                hintText: 'Leave blank for unencrypted JSON',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Export'),
          ),
        ],
      ),
    );

    final password = passwordController.text;
    passwordController.dispose();

    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await ref
          .read(backupServiceProvider)
          .buildBackupJson(
            password: password.isEmpty ? null : password,
            label: 'Exported backup',
          );
      final docsDir = await getApplicationDocumentsDirectory();
      final exportDir = Directory(p.join(docsDir.path, 'exports'));
      await exportDir.create(recursive: true);
      final file = File(p.join(exportDir.path, '${result.metadata.id}.json'));
      await file.writeAsString(result.jsonText);

      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Backup Exported'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Saved ${result.metadata.encrypted ? "encrypted " : ""}backup (${_formatBytes(result.metadata.byteSize)}) to:',
              ),
              const SizedBox(height: AppSpacing.sm),
              SelectableText(
                file.path,
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: result.jsonText));
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: const Text('Copy JSON'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importBackup() async {
    final jsonOrPathController = TextEditingController();
    final passwordController = TextEditingController();
    final shouldInspect = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Import Backup File'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppTextField(
              controller: jsonOrPathController,
              label: 'Backup JSON or File Path',
              maxLines: 3,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password (if encrypted)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Preview Backup'),
          ),
        ],
      ),
    );

    final rawInput = jsonOrPathController.text.trim();
    final password = passwordController.text;
    jsonOrPathController.dispose();
    passwordController.dispose();

    if (shouldInspect != true || rawInput.isEmpty || !mounted) return;

    try {
      String rawJson = rawInput;
      if (!rawInput.startsWith('{')) {
        final file = File(rawInput);
        if (!await file.exists()) {
          throw const BackupException('Backup file not found at that path.');
        }
        rawJson = await file.readAsString();
      }
      final preview = ref
          .read(backupServiceProvider)
          .inspectBackup(rawJson, password: password.isEmpty ? null : password);
      if (!mounted) return;
      await _confirmAndRestore(preview);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _previewLocalAndRestore(BackupMetadata meta) async {
    try {
      final raw = await ref
          .read(backupServiceProvider)
          .readLocalBackupRaw(meta.id);
      final preview = ref.read(backupServiceProvider).inspectBackup(raw);
      if (!mounted) return;
      await _confirmAndRestore(preview);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not read backup: $e')));
    }
  }

  Future<void> _confirmAndRestore(BackupPreview preview) async {
    final m = preview.metadata;
    final dateFmt = DateFormat.yMMMd().add_jm();
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Restore Backup?',
      message:
          'Created: ${dateFmt.format(m.createdAt.toLocal())}\n'
          'Size: ${_formatBytes(m.byteSize)} • Schema v${m.schemaVersion}\n'
          'Accounts: ${m.accountCount} • Ledgers: ${m.ledgerCount} • '
          'Transactions: ${m.transactionCount} • Budgets: ${m.budgetCount}\n\n'
          'A local recovery snapshot will be created before replacing existing records.',
      confirmLabel: 'Restore Now',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      await ref
          .read(financeStateProvider.notifier)
          .restoreFromBackupPreview(preview);
      await _refreshList();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Backup restored. Recovery snapshot saved.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateFmt = DateFormat.yMMMd().add_jm();

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Restore')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Card(
            margin: EdgeInsets.zero,
            color: colorScheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_outlined, color: colorScheme.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Offline-only backups: no automatic upload or cloud sync. '
                      'Exported files leave the app sandbox and you control where they are stored.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _createManualBackup,
                icon: const Icon(Icons.backup_outlined),
                label: const Text('Create Backup'),
              ),
              FilledButton.tonalIcon(
                onPressed: _busy ? null : _exportBackup,
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('Export File'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _importBackup,
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('Import File'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Local Backups & Recovery Snapshots (${_backups.length})',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_backups.isEmpty)
            const AppEmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'No local backups yet',
              description:
                  'Create a manual backup or export an encrypted copy for safekeeping.',
            )
          else
            for (final meta in _backups) ...[
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: Icon(
                    meta.isRecoverySnapshot
                        ? Icons.history_rounded
                        : Icons.save_outlined,
                  ),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          meta.label ??
                              (meta.isRecoverySnapshot
                                  ? 'Recovery Snapshot'
                                  : 'Manual Backup'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (meta.isRecoverySnapshot) ...[
                        const SizedBox(width: AppSpacing.xs),
                        const AppStatusBadge(
                          label: 'Snapshot',
                          tone: StatusTone.warning,
                        ),
                      ],
                    ],
                  ),
                  subtitle: Text(
                    '${dateFmt.format(meta.createdAt.toLocal())} • '
                    '${_formatBytes(meta.byteSize)} • '
                    '${meta.transactionCount} tx',
                  ),
                  trailing: TextButton(
                    onPressed: _busy
                        ? null
                        : () => _previewLocalAndRestore(meta),
                    child: const Text('Restore'),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
        ],
      ),
    );
  }
}
