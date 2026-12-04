import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _Dest {
  const _Dest(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const _dests = [
  _Dest('Records', Icons.receipt_long_outlined, Icons.receipt_long),
  _Dest('Analysis', Icons.donut_large_outlined, Icons.donut_large),
  _Dest('Budgets', Icons.savings_outlined, Icons.savings),
  _Dest('Accounts', Icons.account_balance_wallet_outlined, Icons.account_balance_wallet),
  _Dest('More', Icons.more_horiz, Icons.more_horiz),
];

/// The frame around every tab. It adapts to the screen width:
/// - phones (< 640 px): bottom navigation bar, like MyMoney
/// - tablets and web (≥ 640 px): a side rail, which grows labels at ≥ 1000 px
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  /// Tabs remember where you were (an account's page stays open while you
  /// check Records), and tapping the tab you're on goes back to its start.
  /// More is a menu, though: it always opens at the menu, not at the last
  /// page you opened from it.
  void _go(int i) =>
      shell.goBranch(i, initialLocation: i == shell.currentIndex || _dests[i].label == 'More');

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;

    if (width < 640) {
      return Scaffold(
        body: shell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: _go,
          destinations: [
            for (final d in _dests)
              NavigationDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon), label: d.label),
          ],
        ),
      );
    }

    final extended = width >= 1000;
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: extended,
            selectedIndex: shell.currentIndex,
            onDestinationSelected: _go,
            labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: _Brand(compact: !extended),
            ),
            destinations: [
              for (final d in _dests)
                NavigationRailDestination(
                  icon: Icon(d.icon),
                  selectedIcon: Icon(d.selectedIcon),
                  label: Text(d.label),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          // Keep content readable on very wide screens.
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960), child: shell),
            ),
          ),
        ],
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final mark = CircleAvatar(
      backgroundColor: c.primary,
      foregroundColor: c.onPrimary,
      child: const Text('Mo', style: TextStyle(fontWeight: FontWeight.w700)),
    );
    if (compact) return mark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 10),
        Text('EveryDay Mo', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      ],
    );
  }
}
