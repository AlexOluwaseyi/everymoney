import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';

/// Every "+" that adds a record goes through here. A record needs an
/// account to come from, so with no active account this opens the
/// add-account form instead and says why.
///
/// [toAccountId] starts a transfer into that account (e.g. "Add money" to a
/// savings goal).
void openNewEntry(BuildContext context, WidgetRef ref, {String? accountId, String? toAccountId}) {
  // Null while accounts are still loading: let the editor wait for them.
  final accounts = ref.read(accountsProvider).value;
  if (accounts != null && !accounts.any((a) => !a.account.archived)) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Add an account first: every record comes out of, or goes into, one.')),
    );
    context.go('/accounts?add=1');
    return;
  }
  final query = {
    'account': ?accountId,
    if (toAccountId != null) ...{'kind': 'transfer', 'to': toAccountId},
  };
  context.push(Uri(path: '/entry/new', queryParameters: query.isEmpty ? null : query).toString());
}
