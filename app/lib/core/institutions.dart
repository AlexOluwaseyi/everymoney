import '../data/db/tables.dart';

/// Banks and apps to suggest when adding an account, with the account type
/// each one usually is. Carried over from the original EveryDay Mo.
const institutions = <String, AccountKind>{
  // Commercial banks
  'Access Bank': AccountKind.bank, 'Citibank Nigeria': AccountKind.bank,
  'Ecobank': AccountKind.bank, 'Fidelity Bank': AccountKind.bank,
  'First Bank': AccountKind.bank, 'FCMB': AccountKind.bank,
  'Globus Bank': AccountKind.bank, 'GTBank': AccountKind.bank,
  'Jaiz Bank': AccountKind.bank, 'Keystone Bank': AccountKind.bank,
  'Lotus Bank': AccountKind.bank, 'Optimus Bank': AccountKind.bank,
  'Parallex Bank': AccountKind.bank, 'Polaris Bank': AccountKind.bank,
  'PremiumTrust Bank': AccountKind.bank, 'Providus Bank': AccountKind.bank,
  'Signature Bank': AccountKind.bank, 'Stanbic IBTC': AccountKind.bank,
  'Standard Chartered': AccountKind.bank, 'Sterling Bank': AccountKind.bank,
  'SunTrust Bank': AccountKind.bank, 'TAJBank': AccountKind.bank,
  'Titan Trust Bank': AccountKind.bank, 'Union Bank': AccountKind.bank,
  'UBA': AccountKind.bank, 'Unity Bank': AccountKind.bank,
  'Wema Bank / ALAT': AccountKind.bank, 'Zenith Bank': AccountKind.bank,
  // Digital banks & wallets
  'OPay': AccountKind.wallet, 'Moniepoint': AccountKind.wallet,
  'PalmPay': AccountKind.wallet, 'Kuda': AccountKind.wallet,
  'Carbon': AccountKind.wallet, 'FairMoney': AccountKind.wallet,
  'VFD / VBank': AccountKind.wallet, 'Paga': AccountKind.wallet,
  'Chipper Cash': AccountKind.wallet, 'Grey': AccountKind.wallet,
  'Payoneer': AccountKind.wallet,
  // Savings apps
  'PiggyVest': AccountKind.savings, 'Cowrywise': AccountKind.savings,
  'Kuda Save': AccountKind.savings,
  // Investment apps
  'Bamboo': AccountKind.investment, 'Risevest': AccountKind.investment,
  'Trove': AccountKind.investment, 'Chaka': AccountKind.investment,
  'Pension (RSA)': AccountKind.investment,
  'Stanbic IBTC Asset Management': AccountKind.investment,
  'ARM Investment': AccountKind.investment, 'Meristem': AccountKind.investment,
  'United Capital': AccountKind.investment, 'FBNQuest': AccountKind.investment,
  'Afrinvest': AccountKind.investment,
  'Chapel Hill Denham': AccountKind.investment,
  'Vetiva': AccountKind.investment, 'Lotus Capital': AccountKind.investment,
  'CardinalStone': AccountKind.investment, 'Binance': AccountKind.investment,
  // Lenders
  'Renmoney': AccountKind.debt, 'Branch': AccountKind.debt,
  'Aella': AccountKind.debt, 'QuickCheck': AccountKind.debt,
  'Easybuy': AccountKind.debt, 'Cooperative': AccountKind.debt,
};

/// The platform dropdown for investments, in the original app's order. You
/// can also type one that isn't here; platforms already used are offered too.
const investmentPlatforms = [
  'Bamboo', 'Risevest', 'Trove', 'Chaka', 'Cowrywise', 'PiggyVest', //
  'Stanbic IBTC Asset Management', 'ARM Investment', 'Meristem', 'United Capital',
  'FBNQuest', 'Afrinvest', 'Chapel Hill Denham', 'Vetiva', 'Lotus Capital',
  'CardinalStone', 'Binance', 'Pension (RSA)',
];

/// What an investment is, from the original app.
const investmentTypes = [
  'Stocks (NGX)', 'US stocks', 'Money market', 'Bonds / T-bills', 'Mutual fund', //
  'Dollar fund', 'Savings app', 'Crypto', 'Real estate', 'Business', 'Other',
];
