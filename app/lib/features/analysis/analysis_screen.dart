import 'package:material_ui/material_ui.dart';

import '../../core/widgets/placeholder_view.dart';
import '../cycles/cycle_button.dart';

class AnalysisScreen extends StatelessWidget {
  const AnalysisScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Analysis'), actions: const [CycleButton()]),
      body: const PlaceholderView(
        icon: Icons.donut_large_outlined,
        title: 'Are you gaining or losing?',
        message: 'The verdict for each cycle, a spending donut and ranked categories. Coming in Phase 4.',
      ),
    );
  }
}
