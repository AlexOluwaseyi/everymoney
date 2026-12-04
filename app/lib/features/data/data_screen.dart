import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/dates.dart';
import '../../data/backup/backup.dart';
import '../../data/backup/legacy_import.dart';
import '../../data/providers.dart';
import '../period/period_nav.dart';

/// Backups (save, copy, restore) and bringing data in from the old app or
/// from a bank.
class DataScreen extends ConsumerWidget {
  const DataScreen({super.key});

  Future<void> _saveFile(BuildContext context, WidgetRef ref) async {
    final text = await Backup.export(ref.read(databaseProvider));
    final name = 'everyday-mo-backup-${DateTime.now().toIso8601String().substring(0, 10)}.json';
    // On a phone this opens the share sheet (save to Files, Drive, email…);
    // in a browser without sharing it downloads the file.
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(utf8.encode(text), mimeType: 'application/json', name: name)],
      fileNameOverrides: [name],
      subject: 'EveryDay Mo backup',
    ));
  }

  Future<void> _copy(BuildContext context, WidgetRef ref) async {
    final text = await Backup.export(ref.read(databaseProvider));
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Backup copied. Paste it somewhere safe, like a note or an email to yourself.')));
    }
  }

  Future<void> _pickFile(BuildContext context, WidgetRef ref) async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['json', 'txt']);
    if (files.isEmpty || !context.mounted) return;
    final text = utf8.decode(await files.first.readAsBytes(), allowMalformed: true);
    if (context.mounted) await bringIn(context, ref, text);
  }

  Future<void> _paste(BuildContext context, WidgetRef ref) async {
    final text = await showDialog<String>(context: context, builder: (_) => const _PasteDialog());
    if (text != null && text.trim().isNotEmpty && context.mounted) await bringIn(context, ref, text);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    Widget header(String s) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
          child: Text(s, style: t.textTheme.titleSmall?.copyWith(color: t.colorScheme.primary)),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Data & backup')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Text('Your records live only on this device. Save a backup now and then, '
                'so a lost phone or a cleared browser doesn’t take them with it.'),
          ),
          header('Back up'),
          ListTile(
            leading: const Icon(Icons.save_alt),
            title: const Text('Save a backup file'),
            subtitle: const Text('Share it to Files, Google Drive or email'),
            onTap: () => _saveFile(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.copy),
            title: const Text('Copy backup as text'),
            onTap: () => _copy(context, ref),
          ),
          header('Restore or import'),
          ListTile(
            leading: const Icon(Icons.file_open_outlined),
            title: const Text('Open a backup file'),
            subtitle: const Text('From this app, or from the old EveryDay Mo'),
            onTap: () => _pickFile(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.content_paste),
            title: const Text('Paste a backup'),
            subtitle: const Text('The old EveryDay Mo’s Settings → Copy backup works too'),
            onTap: () => _paste(context, ref),
          ),
          header('From your bank'),
          ListTile(
            leading: const Icon(Icons.account_balance_outlined),
            title: const Text('Import bank alerts or a statement'),
            subtitle: const Text('Paste debit/credit alerts, or open a CSV export'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/more/data/import'),
          ),
        ],
      ),
    );
  }
}

/// Works out what [text] is and brings it in: a backup from this app
/// (restore, replacing everything) or one from the old app (import, adding).
Future<void> bringIn(BuildContext context, WidgetRef ref, String text) async {
  final db = ref.read(databaseProvider);
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (LegacyImport.looksLike(text)) {
      final ok = await _confirm(context,
          title: 'Import from the old EveryDay Mo?',
          body: 'Accounts, entries, goals, investments, debts, IOUs, cycles and budgets are added to what’s here. '
              'Importing the same backup again adds nothing new.',
          action: 'Import');
      if (!ok) return;
      final report = await LegacyImport.run(db, text);
      ref.read(selectedCycleProvider.notifier).select(null);
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Imported'),
            content: Text(report.lines.join('\n\n')),
            actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Done'))],
          ),
        );
      }
      return;
    }

    final s = Backup.summarize(text);
    if (!context.mounted) return;
    final ok = await _confirm(context,
        title: 'Restore this backup?',
        body: 'It has ${s.accounts} accounts, ${s.entries} entries and ${s.cycles} cycles'
            '${s.exportedAt == null ? '' : ', saved ${fmtDate(s.exportedAt!)} at ${fmtTime(s.exportedAt!)}'}.\n\n'
            'Everything currently in the app is replaced. Save a backup of it first if you might need it.',
        action: 'Replace everything');
    if (!ok) return;
    await Backup.restore(db, text);
    ref.read(selectedCycleProvider.notifier).select(null);
    messenger.showSnackBar(const SnackBar(content: Text('Backup restored')));
  } on BackupException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

Future<bool> _confirm(BuildContext context, {required String title, required String body, required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

class _PasteDialog extends StatefulWidget {
  const _PasteDialog();

  @override
  State<_PasteDialog> createState() => _PasteDialogState();
}

class _PasteDialogState extends State<_PasteDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Paste a backup'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: _ctrl,
            minLines: 6,
            maxLines: 10,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: const InputDecoration(hintText: '{ … }', border: OutlineInputBorder()),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, _ctrl.text), child: const Text('Continue')),
        ],
      );
}
