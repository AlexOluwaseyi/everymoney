import 'dart:async';

import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';

import 'core/money.dart';
import 'core/router.dart';
import 'core/theme.dart';
import 'data/providers.dart';
import 'features/links/app_links.dart';
import 'features/reminders/reminders.dart';

void main() {
  // Web addresses like /everymoney/records instead of /everymoney/#/records.
  // (Does nothing on phones.) Hosting must then send unknown paths to the
  // app: the GitHub Pages deploy copies index.html to 404.html for that.
  usePathUrlStrategy();
  final binding = WidgetsFlutterBinding.ensureInitialized();
  appLinkInbox.listen(); // links from the home-screen widgets
  // Keep the loading screen up until the database has answered (see
  // EverydayMoApp), instead of showing a spinner on every tab. On the web the
  // first visit downloads SQLite before that, which can take a few seconds.
  // Flutter still builds the app underneath; it just doesn't show it yet.
  FlutterNativeSplash.preserve(widgetsBinding: binding);
  // Never leave anyone stuck on it, even if the database can't open.
  Timer(const Duration(seconds: 30), FlutterNativeSplash.remove);

  // ProviderScope is where Riverpod keeps every provider's state. It must
  // wrap the whole app.
  runApp(const ProviderScope(child: EverydayMoApp()));
}

const _themeModes = {'light': ThemeMode.light, 'dark': ThemeMode.dark};

class EverydayMoApp extends ConsumerWidget {
  const EverydayMoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Settings are the first thing read from the database, so once they
    // arrive (or fail) the database is ready: the loading screen can go.
    ref.listen(prefsProvider, (_, next) {
      if (!next.isLoading) FlutterNativeSplash.remove();
    });
    final prefs = ref.watch(prefsProvider).value ?? const {};
    final currency = prefs['currency'] ?? 'NGN';
    Money.currency = currency;

    return MaterialApp.router(
      title: 'EveryDay Mo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeModes[prefs['themeMode']] ?? ThemeMode.system,
      routerConfig: appRouter,
      // Every amount on screen reads Money.currency while it's drawn. A new
      // key when the currency changes rebuilds the screens beneath, so they
      // all switch at once; the router keeps you on the same page.
      builder: (context, child) => ReminderSync(
        child: AppLinks(child: KeyedSubtree(key: ValueKey(currency), child: child!)),
      ),
    );
  }
}
