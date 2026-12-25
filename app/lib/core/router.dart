import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../data/db/tables.dart';
import '../features/accounts/account_detail_screen.dart';
import '../features/accounts/accounts_screen.dart';
import '../features/analysis/analysis_screen.dart';
import '../features/books/balance_books_screen.dart';
import '../features/budgets/budgets_screen.dart';
import '../features/categories/categories_screen.dart';
import '../features/cycles/cycles_screen.dart';
import '../features/data/data_screen.dart';
import '../features/data/import_screen.dart';
import '../features/goals/goals_screen.dart';
import '../features/investments/investments_screen.dart';
import '../features/plan/plan_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/entries/entry_editor_screen.dart';
import '../features/more/more_screen.dart';
import '../features/records/records_screen.dart';
import 'app_links.dart';
import 'widgets/app_shell.dart';

/// One "branch" per tab. StatefulShellRoute keeps each tab's own navigation
/// stack alive, so switching tabs and back returns you to where you were.
/// On the web each tab also gets a real URL (/records, /accounts…), so the
/// browser's back button and bookmarks work.
///
/// Routes outside the shell (like /entry) open full-screen, over the tabs.
final appRouter = GoRouter(
  initialLocation: '/records',
  // An address that isn't a page (a typo, an old bookmark) opens Records.
  // So does a widget's link (everydaymo://…): AppLinks takes it from there.
  redirect: (_, state) =>
      state.uri.path == '/' || state.uri.path.isEmpty || AppLink.parse(state.uri) != null ? '/records' : null,
  onException: (_, _, router) => router.go('/records'),
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        _branch('/records', (_) => const RecordsScreen()),
        _branch(
          '/analysis',
          (_) => const AnalysisScreen(),
          children: [GoRoute(path: 'plan', builder: (_, _) => const PlanScreen())],
        ),
        _branch('/budgets', (_) => const BudgetsScreen()),
        _branch(
          '/accounts',
          (s) => AccountsScreen(openAddForm: s.uri.queryParameters['add'] == '1'),
          children: [
            GoRoute(path: ':id', builder: (_, s) => AccountDetailScreen(accountId: s.pathParameters['id']!)),
          ],
        ),
        _branch(
          '/more',
          (_) => const MoreScreen(),
          children: [
            GoRoute(path: 'cycles', builder: (_, _) => const CyclesScreen()),
            GoRoute(path: 'categories', builder: (_, _) => const CategoriesScreen()),
            GoRoute(path: 'goals', builder: (_, _) => const GoalsScreen()),
            GoRoute(
              path: 'investments',
              builder: (_, s) => InvestmentsScreen(openAddForm: s.uri.queryParameters['add'] == '1'),
              // A holding opens inside the More tab, so Back returns here.
              routes: [
                GoRoute(path: ':id', builder: (_, s) => AccountDetailScreen(accountId: s.pathParameters['id']!)),
              ],
            ),
            GoRoute(path: 'settings', builder: (_, _) => const SettingsScreen()),
            GoRoute(
              path: 'data',
              builder: (_, _) => const DataScreen(),
              routes: [GoRoute(path: 'import', builder: (_, _) => const ImportScreen())],
            ),
          ],
        ),
      ],
    ),
    GoRoute(path: '/balance', builder: (_, s) => BalanceBooksScreen(cycleId: s.uri.queryParameters['cycle'])),
    // `/entry/new` must come before `/entry/:id`, or "new" would be read as an id.
    GoRoute(
      path: '/entry/new',
      builder: (_, s) => EntryEditorScreen(
        initialKind: EntryKind.values.asNameMap()[s.uri.queryParameters['kind']],
        initialAccountId: s.uri.queryParameters['account'],
        initialToAccountId: s.uri.queryParameters['to'],
        request: s.extra,
      ),
    ),
    GoRoute(path: '/entry/:id', builder: (_, s) => EntryEditorScreen(entryId: s.pathParameters['id'])),
  ],
);

StatefulShellBranch _branch(String path, Widget Function(GoRouterState) screen, {List<RouteBase> children = const []}) =>
    StatefulShellBranch(
      routes: [GoRoute(path: path, builder: (_, s) => screen(s), routes: children)],
    );
