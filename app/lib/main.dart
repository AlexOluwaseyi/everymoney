import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router.dart';
import 'core/theme.dart';

void main() {
  // ProviderScope is where Riverpod keeps every provider's state. It must
  // wrap the whole app.
  runApp(const ProviderScope(child: EverydayMoApp()));
}

class EverydayMoApp extends StatelessWidget {
  const EverydayMoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'EveryDay Mo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      routerConfig: appRouter,
    );
  }
}
