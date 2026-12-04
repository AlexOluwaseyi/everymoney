import 'package:material_ui/material_ui.dart';

import '../../data/db/app_database.dart';

extension AccountKindUi on AccountKind {
  String get label => switch (this) {
        AccountKind.bank => 'Bank account',
        AccountKind.wallet => 'Fintech wallet',
        AccountKind.cash => 'Cash',
        AccountKind.savings => 'Savings',
        AccountKind.investment => 'Investment',
        AccountKind.debt => 'Debt · you owe',
        AccountKind.lent => 'Loan · owed to you',
      };

  /// How money moves in and out of the accounts that track other people's
  /// money. Shown in the account form and on the account's page.
  String? get moneyHint => switch (this) {
        AccountKind.debt => 'Paying it back is a transfer into this account. Borrowing more is a transfer out of it.',
        AccountKind.lent => 'Being paid back is a transfer out of this account. Lending more is a transfer into it.',
        _ => null,
      };

  IconData get icon => switch (this) {
        AccountKind.bank => Icons.account_balance_outlined,
        AccountKind.wallet => Icons.account_balance_wallet_outlined,
        AccountKind.cash => Icons.payments_outlined,
        AccountKind.savings => Icons.savings_outlined,
        AccountKind.investment => Icons.trending_up,
        AccountKind.debt => Icons.credit_card_outlined,
        AccountKind.lent => Icons.handshake_outlined,
      };
}

const accountColors = <int>[
  0xFF7C3AED, 0xFF0E9F78, 0xFF0284C7, 0xFFDB2777,
  0xFFEA580C, 0xFFCA8A04, 0xFF475569, 0xFFE11D48,
];

class AccountAvatar extends StatelessWidget {
  const AccountAvatar(this.account, {super.key, this.radius = 20});
  final Account account;
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: Color(account.colorValue),
        foregroundColor: Colors.white,
        child: Icon(account.kind.icon, size: radius),
      );
}
