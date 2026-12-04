import 'package:material_ui/material_ui.dart';

import '../../core/widgets/placeholder_view.dart';

class RecordsScreen extends StatelessWidget {
  const RecordsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Records')),
      body: const PlaceholderView(
        icon: Icons.receipt_long_outlined,
        title: 'Your entries will live here',
        message: 'Income, expenses and transfers, grouped by day, with the b/f and c/f for the cycle. Coming in Phase 1.',
      ),
    );
  }
}
