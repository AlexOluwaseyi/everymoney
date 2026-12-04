import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cycles.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/ledger.dart';
import '../../data/providers.dart';

/// b/f → money in → spent → balance checks → c/f for the period on screen,
/// with a per-account breakdown and the "Balance the books" action.
///
/// Collapsed it is one line ("b/f … → c/f …") so entries stay near the top
/// of Records on a phone; tap it to open the full breakdown.
class BooksCard extends ConsumerStatefulWidget {
  const BooksCard({super.key, required this.info});
  final PeriodInfo info;

  @override
  ConsumerState<BooksCard> createState() => _BooksCardState();
}

class _BooksCardState extends ConsumerState<BooksCard> {
  bool _expanded = false;
  bool _byAccount = false;

  @override
  Widget build(BuildContext context) {
    final ledger = ref.watch(ledgerProvider(widget.info.period)).value;
    if (ledger == null) return const SizedBox.shrink();
    final t = Theme.of(context);
    final money = context.money;
    final cycle = widget.info.cycle;
    final balanced = cycle?.reconciledAt != null;
    final p = widget.info.period, now = DateTime.now();
    // Still going: an open cycle, or a month/period that contains today.
    final running = cycle != null
        ? cycle.endAt == null
        : (p.start == null || !now.isBefore(p.start!)) &&
              (p.end == null || now.isBefore(p.end!));

    Widget line(
      String label,
      int v, {
      Color? color,
      bool bold = false,
      bool signed = false,
    }) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: bold ? t.textTheme.titleSmall : t.textTheme.bodyMedium,
            ),
          ),
          Text(
            Money.format(v, signed: signed),
            style: (bold ? t.textTheme.titleMedium : t.textTheme.bodyMedium)
                ?.copyWith(color: color),
          ),
        ],
      ),
    );

    final summary = InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => setState(() => _expanded = !_expanded),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(
          children: [
            Icon(
              Icons.balance_outlined,
              size: 20,
              color: t.colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'b/f '),
                    TextSpan(
                      text: Money.format(ledger.bf),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const TextSpan(text: '  →  c/f '),
                    TextSpan(
                      text: Money.format(ledger.cf),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                style: t.textTheme.bodyMedium,
              ),
            ),
            if (balanced)
              Tooltip(
                message: 'Balanced on ${fmtDate(cycle!.reconciledAt!)}',
                child: Icon(
                  Icons.verified_outlined,
                  size: 20,
                  color: money.income,
                  semanticLabel: 'Balanced',
                ),
              ),
            Icon(
              _expanded ? Icons.expand_less : Icons.expand_more,
              semanticLabel: _expanded ? 'Hide books' : 'Show books',
            ),
          ],
        ),
      ),
    );

    if (!_expanded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Card(child: summary),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            summary,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (balanced)
                    Text(
                      'Balanced on ${fmtDate(cycle!.reconciledAt!)}. Unlock to change entries in it.',
                      style: t.textTheme.bodySmall?.copyWith(
                        color: money.income,
                      ),
                    ),
                  line('Brought forward (b/f)', ledger.bf),
                  line('+ Money in', ledger.income, color: money.income),
                  line('− Spent', -ledger.spent, color: money.expense),
                  if (ledger.adjustmentsNet != 0)
                    line(
                      '± Balance checks',
                      ledger.adjustmentsNet,
                      signed: true,
                      color: ledger.adjustmentsNet < 0
                          ? money.expense
                          : money.income,
                    ),
                  if (ledger.valueChangeNet != 0)
                    line(
                      '± Investment value',
                      ledger.valueChangeNet,
                      signed: true,
                      color: ledger.valueChangeNet < 0 ? money.expense : money.income,
                    ),
                  if (ledger.topUps != 0)
                    line('+ Put into investments from outside', ledger.topUps, color: money.income),
                  if (ledger.movedNet != 0)
                    line(
                      '± Moved to/from accounts not in the total',
                      ledger.movedNet,
                      signed: true,
                      color: ledger.movedNet < 0 ? money.expense : money.income,
                    ),
                  if (ledger.withdrawals != 0)
                    line('− Taken out of investments to outside', -ledger.withdrawals, color: money.expense),
                  const Divider(height: 12),
                  line(
                    running
                        ? 'Carried forward so far (c/f)'
                        : 'Carried forward (c/f)',
                    ledger.cf,
                    bold: true,
                  ),
                  if (_byAccount) ..._accountRows(context, ledger),
                  // Wrap, not Row: on narrow phones the button moves to its own
                  // line instead of overflowing.
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: () =>
                            setState(() => _byAccount = !_byAccount),
                        icon: Icon(
                          _byAccount ? Icons.expand_less : Icons.expand_more,
                        ),
                        label: const Text('By account'),
                      ),
                      if (cycle != null && balanced)
                        TextButton(
                          onPressed: () => ref
                              .read(booksRepositoryProvider)
                              .unlock(cycle.id),
                          child: const Text('Unlock'),
                        )
                      else if (cycle != null || running)
                        FilledButton.tonal(
                          onPressed: () => context.push(
                            cycle == null
                                ? '/balance'
                                : '/balance?cycle=${cycle.id}',
                          ),
                          child: Text(
                            running ? 'Check balances' : 'Balance the books',
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _accountRows(BuildContext context, PeriodLedger ledger) {
    final t = Theme.of(context);
    final rows = ledger.accounts.where((a) => a.touched).toList();
    return [
      const SizedBox(height: 8),
      for (final a in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.account.name, style: t.textTheme.bodyMedium),
                    Text(
                      'b/f ${Money.format(a.bf)} · in ${Money.format(a.moneyIn)} · out ${Money.format(a.moneyOut)}',
                      style: t.textTheme.bodySmall?.copyWith(
                        color: t.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                Money.format(a.cf),
                style: t.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
    ];
  }
}
