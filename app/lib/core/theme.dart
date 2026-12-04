import 'package:material_ui/material_ui.dart';

const brandPurple = Color(0xFF7C3AED);

/// Colours that mean something (money in, money out, moved) don't belong in
/// Material's ColorScheme, so they live in a ThemeExtension. Read them with
/// `context.money.income`.
@immutable
class MoneyColors extends ThemeExtension<MoneyColors> {
  const MoneyColors({required this.income, required this.expense, required this.transfer});

  final Color income;
  final Color expense;
  final Color transfer;

  static const light = MoneyColors(
    income: Color(0xFF0E9F78),
    expense: Color(0xFFE11D48),
    transfer: Color(0xFF0284C7),
  );
  static const dark = MoneyColors(
    income: Color(0xFF34D399),
    expense: Color(0xFFFB7185),
    transfer: Color(0xFF38BDF8),
  );

  @override
  MoneyColors copyWith({Color? income, Color? expense, Color? transfer}) => MoneyColors(
        income: income ?? this.income,
        expense: expense ?? this.expense,
        transfer: transfer ?? this.transfer,
      );

  @override
  MoneyColors lerp(MoneyColors? other, double t) {
    if (other == null) return this;
    return MoneyColors(
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      transfer: Color.lerp(transfer, other.transfer, t)!,
    );
  }
}

extension MoneyColorsX on BuildContext {
  MoneyColors get money => Theme.of(this).extension<MoneyColors>()!;
}

abstract final class AppTheme {
  static ThemeData light() => _build(Brightness.light, MoneyColors.light);
  static ThemeData dark() => _build(Brightness.dark, MoneyColors.dark);

  static ThemeData _build(Brightness b, MoneyColors money) {
    // fromSeed generates a full, accessible palette from one brand colour.
    final scheme = ColorScheme.fromSeed(seedColor: brandPurple, brightness: b);
    return ThemeData(
      colorScheme: scheme,
      brightness: b,
      extensions: [money],
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
    );
  }
}
