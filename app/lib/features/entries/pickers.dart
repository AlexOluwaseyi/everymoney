import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/icons.dart';
import '../../core/money.dart';
import '../../data/db/app_database.dart';
import '../../data/models.dart';
import '../accounts/account_style.dart';

/// Bottom sheet listing accounts. Returns the chosen account's id.
Future<String?> pickAccount(
  BuildContext context, {
  required List<AccountWithBalance> accounts,
  required String title,
  String? exclude,
}) {
  final usable = accounts.where((a) => !a.account.archived && a.account.id != exclude).toList();
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .7),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(title, style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final a in usable)
              ListTile(
                leading: AccountAvatar(a.account),
                title: Text(a.account.name),
                subtitle: Text(a.account.kind.label),
                trailing: Text(Money.format(a.balance)),
                onTap: () => Navigator.pop(context, a.account.id),
              ),
            if (usable.isEmpty)
              const ListTile(title: Text('No accounts yet')),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('Add an account'),
              onTap: () {
                Navigator.pop(context);
                context.go('/accounts?add=1');
              },
            ),
          ],
        ),
      ),
    ),
  );
}

/// Bottom sheet with a grid of categories. Returns the chosen category's id.
Future<String?> pickCategory(BuildContext context, {required List<Category> categories}) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .7),
        child: GridView.extent(
          shrinkWrap: true,
          maxCrossAxisExtent: 110,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          childAspectRatio: .95,
          children: [
            for (final c in categories)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.pop(context, c.id),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: Color(c.colorValue),
                      foregroundColor: Colors.white,
                      child: Icon(iconFor(c.iconKey)),
                    ),
                    const SizedBox(height: 6),
                    Text(c.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
