import 'tables.dart';

/// Starter categories, inserted once when the database is first created.
/// "Savings", "Investment", "Transfer in/out" and "Debt repayment" are
/// deliberately missing: those are transfers between accounts, not income
/// or spending.
const defaultCategories = <(String name, CategoryKind kind, String icon, int color)>[
  ('Salary', CategoryKind.income, 'salary', 0xFF0E9F78),
  ('Business', CategoryKind.income, 'business', 0xFF0284C7),
  ('Freelance / side hustle', CategoryKind.income, 'freelance', 0xFF7C3AED),
  ('Gifts', CategoryKind.income, 'gift', 0xFFDB2777),
  ('Investment returns', CategoryKind.income, 'returns', 0xFF059669),
  ('Refunds', CategoryKind.income, 'refund', 0xFF65A30D),
  ('Other income', CategoryKind.income, 'other_in', 0xFF64748B),
  ('Food & groceries', CategoryKind.expense, 'food', 0xFFDC2626),
  ('Transport & fuel', CategoryKind.expense, 'transport', 0xFF1D4ED8),
  ('Rent & housing', CategoryKind.expense, 'rent', 0xFF7C2D12),
  ('Utilities, airtime & data', CategoryKind.expense, 'utilities', 0xFFCA8A04),
  ('Family & support', CategoryKind.expense, 'family', 0xFFDB2777),
  ('Health', CategoryKind.expense, 'health', 0xFFE11D48),
  ('Education', CategoryKind.expense, 'education', 0xFF4338CA),
  ('Entertainment', CategoryKind.expense, 'entertainment', 0xFF6D28D9),
  ('Shopping & clothing', CategoryKind.expense, 'shopping', 0xFFEA580C),
  ('Tithe & charity', CategoryKind.expense, 'charity', 0xFF0F766E),
  ('Bank charges', CategoryKind.expense, 'bank_charges', 0xFF475569),
  ('Loan interest & fees', CategoryKind.expense, 'loan_interest', 0xFF9F1239),
  ('Miscellaneous', CategoryKind.expense, 'misc', 0xFF78716C),
];
