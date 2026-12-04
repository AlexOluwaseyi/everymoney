import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';

/// Every "+" that adds a record goes through here. A record needs an
/// account to come from, so with no active account this opens the
/// add-account form instead and says why.
void openNewEntry(BuildContext context, WidgetRef ref, {String? accountId}) {
  // Null while accounts are still loading: let the editor wait for them.
  final accounts = ref.read(accountsProvider).value;
  if (accounts != null && !accounts.any((a) => !a.account.archived)) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Add an account first: every record comes out of, or goes into, one.')),
    );
    context.go('/accounts?add=1');
    return;
  }
  context.push(accountId == null ? '/entry/new' : '/entry/new?account=$accountId');
}
