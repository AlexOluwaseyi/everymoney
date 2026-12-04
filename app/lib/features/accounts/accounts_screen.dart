import 'package:material_ui/material_ui.dart';

import '../../core/widgets/placeholder_view.dart';

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Accounts')),
      body: const PlaceholderView(
        icon: Icons.account_balance_wallet_outlined,
        title: 'Every bank, wallet and loan',
        message: 'Balances per account, transfers between them, and a books check at the end of each cycle. Coming in Phase 1.',
      ),
    );
  }
}
