import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/money.dart';
import 'core/router.dart';
import 'core/theme.dart';
import 'data/providers.dart';

void main() {
  // ProviderScope is where Riverpod keeps every provider's state. It must
  // wrap the whole app.
  runApp(const ProviderScope(child: EverydayMoApp()));
}

const _themeModes = {'light': ThemeMode.light, 'dark': ThemeMode.dark};

class EverydayMoApp extends ConsumerWidget {
  const EverydayMoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
      builder: (context, child) => KeyedSubtree(key: ValueKey(currency), child: child!),
    );
  }
}
