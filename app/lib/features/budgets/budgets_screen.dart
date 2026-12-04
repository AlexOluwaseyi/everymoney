import 'package:material_ui/material_ui.dart';

import '../../core/widgets/placeholder_view.dart';
import '../cycles/cycle_button.dart';

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Budgets'), actions: const [CycleButton()]),
      body: const PlaceholderView(
        icon: Icons.savings_outlined,
        title: 'Limits per cycle',
        message: 'Set a limit per category, carry leftovers over, and copy last cycle’s limits in one tap. Coming in Phase 4.',
      ),
    );
  }
}
