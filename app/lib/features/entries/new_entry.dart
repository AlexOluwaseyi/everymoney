import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/db/tables.dart';
import '../../data/providers.dart';

/// Every "+" that adds a record goes through here. A record needs an
/// account to come from, so with no active account this opens the
/// add-account form instead and says why.
///
/// [toAccountId] starts a transfer into that account (e.g. "Add money" to a
/// savings goal). [kind] starts an income or expense (the home-screen
/// widget's buttons); if a new entry is already open, it switches to that
/// kind and keeps what was typed, rather than opening another on top.
void openNewEntry(BuildContext context, WidgetRef ref, {String? accountId, String? toAccountId, EntryKind? kind}) {
  // Null while accounts are still loading: let the editor wait for them.
  final accounts = ref.read(accountsProvider).value;
  if (accounts != null && !accounts.any((a) => !a.account.archived)) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars() // say it once, however often "+" is tapped
      ..showSnackBar(
        const SnackBar(content: Text('Add an account first: every record comes out of, or goes into, one.')),
      );
    context.go('/accounts?add=1');
    return;
  }
  final query = {
    'account': ?accountId,
    'kind': ?kind?.name,
    if (toAccountId != null) ...{'kind': 'transfer', 'to': toAccountId},
  };
  final location = Uri(path: '/entry/new', queryParameters: query.isEmpty ? null : query).toString();
  final router = GoRouter.of(context);
  if (kind != null && router.state.uri.path == '/entry/new') {
    // Replace keeps the open editor, and hands it the new request.
    router.replace(location, extra: ++_requests);
  } else {
    router.push(location);
  }
}

/// Numbers each request to the open editor, so it can tell a new one from
/// being redrawn.
int _requests = 0;
