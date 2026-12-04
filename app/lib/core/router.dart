import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../features/accounts/accounts_screen.dart';
import '../features/analysis/analysis_screen.dart';
import '../features/budgets/budgets_screen.dart';
import '../features/more/more_screen.dart';
import '../features/records/records_screen.dart';
import 'widgets/app_shell.dart';

/// One "branch" per tab. StatefulShellRoute keeps each tab's own navigation
/// stack alive, so switching tabs and back returns you to where you were.
/// On the web each tab also gets a real URL (/records, /accounts…), so the
/// browser's back button and bookmarks work.
final appRouter = GoRouter(
  initialLocation: '/records',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        _branch('/records', const RecordsScreen()),
        _branch('/analysis', const AnalysisScreen()),
        _branch('/budgets', const BudgetsScreen()),
        _branch('/accounts', const AccountsScreen()),
        _branch('/more', const MoreScreen()),
      ],
    ),
  ],
);

StatefulShellBranch _branch(String path, Widget screen) => StatefulShellBranch(
      routes: [GoRoute(path: path, builder: (_, _) => screen)],
    );
