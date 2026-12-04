import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/db/app_database.dart';
import '../../data/investments.dart';
import '../../data/providers.dart';
import '../../data/repositories/books_repository.dart';
import '../books/unlock.dart';
import '../entries/new_entry.dart';
import 'value_chart.dart';

/// Put in / worth now / gain or loss, side by side.
class InvestmentFigures extends StatelessWidget {
  const InvestmentFigures(this.s, {super.key});
  final InvestmentSummary s;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final up = s.gain >= 0;
    Widget fig(String label, String value, {Color? color}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: t.textTheme.titleSmall?.copyWith(color: color)),
          ),
        ],
      ),
    );
    return Row(
      children: [
        fig('Put in', Money.format(s.putIn)),
        fig('Worth now', Money.format(s.value)),
        fig(
          up ? 'Gain' : 'Loss',
          '${Money.format(s.gain, signed: true)}${returnLabel(s)}',
          color: s.gain == 0 ? null : (up ? context.money.income : context.money.expense),
        ),
      ],
    );
  }
}

/// " (+13.0%)", or nothing when nothing was put in.
String returnLabel(InvestmentSummary s) =>
    s.rate == null ? '' : ' (${s.gain >= 0 ? '+' : '−'}${(s.rate!.abs() * 100).toStringAsFixed(1)}%)';

/// "Update value" and "Top up", for an investment.
class InvestmentActions extends ConsumerWidget {
  const InvestmentActions({super.key, required this.account, required this.balance});
  final Account account;
  final int balance;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      FilledButton.tonalIcon(
        onPressed: () => showUpdateValue(context, account, balance),
        icon: const Icon(Icons.trending_up, size: 18),
        label: const Text('Update value'),
      ),
      OutlinedButton.icon(
        // A top-up moves money from one of your accounts, so it is a
        // transfer: it adds to "put in" and never counts as spending.
        onPressed: () => openNewEntry(context, ref, toAccountId: account.id),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Top up'),
      ),
    ],
  );
}

/// Asks what the investment is worth today and records the difference.
Future<void> showUpdateValue(BuildContext context, Account account, int balance) => showDialog<void>(
  context: context,
  builder: (_) => _UpdateValueDialog(account: account, current: balance),
);

/// On an investment account's page: the figures, the actions, and how its
/// value has moved over time.
class InvestmentCard extends ConsumerWidget {
  const InvestmentCard({super.key, required this.account, required this.balance});
  final Account account;
  final int balance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final entries = ref.watch(rawEntriesProvider).value ?? const <Entry>[];
    final s = investmentSummary(account, balance, entries);
    final history = valueHistory(account, entries);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InvestmentFigures(s),
              const SizedBox(height: 12),
              Text(
                'Open your investment app and type the value it shows. The difference is saved as a gain or loss.',
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              if (!account.archived) InvestmentActions(account: account, balance: balance),
              if (history.length > 1) ...[
                const SizedBox(height: 20),
                Text('How it has grown', style: t.textTheme.titleSmall),
                const SizedBox(height: 8),
                ValueChart(points: history),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _UpdateValueDialog extends ConsumerStatefulWidget {
  const _UpdateValueDialog({required this.account, required this.current});
  final Account account;
  final int current;

  @override
  ConsumerState<_UpdateValueDialog> createState() => _UpdateValueDialogState();
}

class _UpdateValueDialogState extends ConsumerState<_UpdateValueDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = Money.parse(_ctrl.text);
    if (v == null || v < 0) {
      setState(() => _error = 'Enter the value your app shows');
      return;
    }
    final repo = ref.read(investmentRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    int diff;
    try {
      diff = await repo.updateValue(widget.account.id, v);
    } on CycleLockedException catch (e) {
      if (!mounted || !await offerUnlock(context, ref.read(booksRepositoryProvider), e)) return;
      diff = await repo.updateValue(widget.account.id, v);
    }
    if (!mounted) return;
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          diff == 0
              ? 'No change'
              : '${diff > 0 ? 'Gain' : 'Loss'} of ${Money.format(diff.abs())} recorded on ${widget.account.name}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Update ${widget.account.name}'),
    content: TextField(
      controller: _ctrl,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onSubmitted: (_) => _save(),
      decoration: InputDecoration(
        labelText: 'What it’s worth today',
        helperText: 'Records say ${Money.format(widget.current)}',
        prefixText: Money.prefix,
        errorText: _error,
        border: const OutlineInputBorder(),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}
