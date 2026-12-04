import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/icons.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';

/// For now this lists the categories straight from the database, which
/// proves storage works on every platform. Settings, goals, IOUs and
/// investments will be added here in later phases.
///
/// ConsumerWidget is a StatelessWidget that can read Riverpod providers
/// through `ref`.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // ref.watch rebuilds this widget whenever the provider emits new data.
    final cats = ref.watch(categoriesProvider(null));

    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      body: cats.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not open the database: $e')),
        data: (list) {
          final income = list.where((c) => c.kind == CategoryKind.income).toList();
          final expense = list.where((c) => c.kind == CategoryKind.expense).toList();
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              _Header('Income categories'),
              ...income.map(_CategoryTile.new),
              _Header('Expense categories'),
              ...expense.map(_CategoryTile.new),
            ],
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile(this.c);
  final Category c;

  @override
  Widget build(BuildContext context) {
    final color = Color(c.colorValue);
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color,
        foregroundColor: Colors.white,
        child: Icon(iconFor(c.iconKey), size: 20),
      ),
      title: Text(c.name),
    );
  }
}
