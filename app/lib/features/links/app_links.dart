import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_links.dart';
import '../../core/router.dart';
import '../../data/db/tables.dart';
import '../../data/providers.dart';
import '../entries/new_entry.dart';

/// Collects links from the phone, and holds the latest until the app is on
/// screen and can open it.
///
/// A link comes in one of two ways: as the app's first address when it
/// started the app, or as a "new address" message. Usually the message means
/// the app was already running, but Android also sends one, very early, when
/// it brings back an app it had closed to save memory. That's why main()
/// starts listening before anything is drawn.
class AppLinkInbox with WidgetsBindingObserver {
  bool _listening = false;
  AppLink? _waiting;
  void Function(AppLink)? _open;

  /// Call before the router is built: observers are asked in the order they
  /// were added, and this one must see links before the router does.
  void listen() {
    if (_listening) return;
    _listening = true;
    WidgetsBinding.instance.addObserver(this);
    final first = Uri.tryParse(WidgetsBinding.instance.platformDispatcher.defaultRouteName);
    if (first != null) _waiting = AppLink.parse(first);
  }

  /// Opens [link] now, or as soon as the app is on screen.
  void add(AppLink link) => _open == null ? _waiting = link : _open!(link);

  /// From now on, hand every link to [open], starting with any that waited.
  void deliverTo(void Function(AppLink) open) {
    _open = open;
    final waiting = _waiting;
    _waiting = null;
    if (waiting != null) open(waiting);
  }

  void stop() {
    WidgetsBinding.instance.removeObserver(this);
    _listening = false;
    _open = null;
    _waiting = null;
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    final link = AppLink.parse(routeInformation.uri);
    if (link == null) return false; // an ordinary address: the router's job
    add(link);
    return true;
  }
}

final appLinkInbox = AppLinkInbox();

/// Opens the links sent by the home-screen widgets, and the new entry a
/// tapped reminder asks for. Wraps the app.
///
/// The router alone would *replace* the page you're on with the link's page,
/// leaving nothing behind it to go back to. This opens links the way the
/// app's own buttons do.
class AppLinks extends ConsumerStatefulWidget {
  const AppLinks({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<AppLinks> createState() => _AppLinksState();
}

class _AppLinksState extends ConsumerState<AppLinks> {
  /// A new entry waiting for the accounts to load. Tapping again meanwhile
  /// changes what it will be, instead of opening a second one.
  bool _entryWaiting = false;
  EntryKind? _waitingKind;

  @override
  void initState() {
    super.initState();
    appLinkInbox.listen(); // main() already has; tests don't run main()
    // The router starts on Records (see its redirect); go on from there.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) appLinkInbox.deliverTo(_open);
    });
  }

  @override
  void dispose() {
    appLinkInbox.stop();
    super.dispose();
  }

  void _open(AppLink link) {
    switch (link) {
      case AppLink.records:
        // Someone halfway through an entry only wants the app back.
        if (!appRouter.state.uri.path.startsWith('/entry/')) _go('/records');
      case AppLink.addIncome:
        _newEntry(EntryKind.income);
      case AppLink.addExpense:
        _newEntry(EntryKind.expense);
      case AppLink.addInvestment:
        _go('/more/investments?add=1');
      case AppLink.newEntry:
        // An entry already open is where they'd record it anyway.
        if (!appRouter.state.uri.path.startsWith('/entry/')) _newEntry(null);
    }
  }

  void _go(String location) {
    _closePopups();
    appRouter.go(location);
  }

  Future<void> _newEntry(EntryKind? kind) async {
    _waitingKind = kind;
    if (_entryWaiting) return;
    _entryWaiting = true;
    try {
      // Without an account there's nothing to record against, and
      // openNewEntry can only tell once they have loaded.
      await ref.read(accountsProvider.future);
    } catch (_) {
      return; // the database didn't open; Records says so
    } finally {
      _entryWaiting = false;
    }
    final inApp = appRouter.routerDelegate.navigatorKey.currentContext;
    if (!mounted || inApp == null || !inApp.mounted) return;
    _closePopups();
    openNewEntry(inApp, ref, kind: _waitingKind);
  }

  /// Closes a date picker or question left open over the page, which would
  /// otherwise sit on top of (or act on) what the link opens.
  void _closePopups() =>
      appRouter.routerDelegate.navigatorKey.currentState?.popUntil((route) => route.settings is Page);

  @override
  Widget build(BuildContext context) => widget.child;
}
