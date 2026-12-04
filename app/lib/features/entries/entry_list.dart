import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/icons.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/db/app_database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/repositories/books_repository.dart';
import '../books/unlock.dart';
import '../investments/top_up.dart';

/// Entries grouped under day headers ("Oct 18, Sunday"), newest first.
///
/// Returns a *sliver*: a piece of a scrolling area. Slivers let a screen put
/// a summary header and this list in one CustomScrollView, so they scroll
/// together and only rows on screen are built, even with thousands of entries.
class EntryListSliver extends StatelessWidget {
  const EntryListSliver({super.key, required this.entries, this.forAccountId});

  final List<EntryView> entries;

  /// On an account's own page, transfers show + or − from its point of view.
  final String? forAccountId;

  @override
  Widget build(BuildContext context) {
    // Flatten into one list of rows: a header whenever the day changes.
    final rows = <Object>[];
    DateTime? day;
    for (final e in entries) {
      final d = startOfDay(e.entry.occurredAt);
      if (day != d) rows.add(day = d);
      rows.add(e);
    }

    return SliverList.builder(
      itemCount: rows.length,
      itemBuilder: (context, i) => switch (rows[i]) {
        final DateTime d => _DayHeader(d),
        final EntryView e => EntryTile(e, forAccountId: forAccountId),
        _ => const SizedBox.shrink(),
      },
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader(this.day);
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(fmtDayHeader(day), style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.onSurfaceVariant)),
    );
  }
}

class EntryTile extends ConsumerWidget {
  const EntryTile(this.view, {super.key, this.forAccountId});

  final EntryView view;
  final String? forAccountId;

  /// Balance checks and value updates aren't edited like normal entries
  /// (they have no category); they can only be removed.
  Future<void> _openSystemEntry(BuildContext context, WidgetRef ref, String title) async {
    final e = view.entry;
    final remove = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text('${Money.format(view.signedAmount(), signed: true)} on ${view.account.name}.\n\n${e.note}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Close')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (remove != true || !context.mounted) return;
    final repo = ref.read(entryRepositoryProvider);
    try {
      await repo.delete(e.id);
    } on CycleLockedException catch (x) {
      if (context.mounted && await offerUnlock(context, ref.read(booksRepositoryProvider), x)) await repo.delete(e.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final money = context.money;
    final e = view.entry;
    final isTransfer = e.kind == EntryKind.transfer;

    final (Color color, IconData icon, String title) = e.kind.isAdjustment
        ? (t.colorScheme.outline, Icons.balance, 'Balance check')
        : e.kind.isValueChange
        ? (t.colorScheme.outline, e.kind == EntryKind.gain ? Icons.trending_up : Icons.trending_down, 'Value change')
        : e.kind == EntryKind.topUp
        ? (money.transfer, Icons.savings_outlined, 'Top-up')
        : e.kind == EntryKind.withdrawal
        ? (money.transfer, Icons.output, 'Withdrawal')
        : isTransfer
        ? (money.transfer, Icons.swap_horiz, 'Transfer')
        : (
            Color(view.category?.colorValue ?? 0xFF78716C),
            iconFor(view.category?.iconKey ?? ''),
            view.category?.name ?? 'Uncategorised',
          );

    final where = isTransfer ? '${view.account.name} → ${view.toAccount?.name ?? '?'}' : view.account.name;
    final subtitle = e.note.isEmpty ? where : '$where  ·  “${e.note}”';

    final int shown;
    final Color amountColor;
    if (isTransfer) {
      // On an account page show which way it moved; elsewhere just the size.
      shown = forAccountId == null ? e.amount : view.signedAmount(accountId: forAccountId);
      amountColor = money.transfer;
    } else {
      shown = view.signedAmount();
      amountColor = shown >= 0 ? money.income : money.expense;
    }

    return ListTile(
      onTap: () => e.kind == EntryKind.topUp
          ? showTopUp(context, view.account, existing: e)
          // Withdrawals, like app-made records, can be looked at and removed.
          : e.kind.isSystem || e.kind == EntryKind.withdrawal
          ? _openSystemEntry(context, ref, title)
          : context.push('/entry/${e.id}'),
      leading: CircleAvatar(backgroundColor: color, foregroundColor: Colors.white, child: Icon(icon, size: 20)),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text(
        Money.format(shown, signed: !isTransfer || forAccountId != null),
        style: t.textTheme.titleSmall?.copyWith(color: amountColor, fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    );
  }
}

/// Shown when a list has nothing in it.
class EmptyHint extends StatelessWidget {
  const EmptyHint({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: t.colorScheme.outline),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(color: t.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
