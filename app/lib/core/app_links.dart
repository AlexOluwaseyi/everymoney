/// The links the home-screen widgets (Android and iPhone) open the app with.
/// app/README.md lists them. The widgets are native code, so if a link
/// changes here it must change there too.
enum AppLink {
  /// Just open the app.
  records,
  addIncome,
  addExpense,
  addInvestment,

  /// A new entry of either kind: a tapped reminder. Only the app itself asks
  /// for this, so it has no link below.
  newEntry;

  static const scheme = 'everydaymo';

  static const _links = {
    'everydaymo://app/records': records,
    'everydaymo://app/entry/new?kind=income': addIncome,
    'everydaymo://app/entry/new?kind=expense': addExpense,
    'everydaymo://app/more/investments?add=1': addInvestment,
  };

  /// What [uri] asks for, or null if it isn't one of our links at all (an
  /// ordinary address inside the app, or on the web). Other apps can send
  /// links too, so only the exact ones above do anything; the rest just open
  /// the app.
  static AppLink? parse(Uri uri) => uri.isScheme(scheme) ? _links['$uri'] ?? records : null;
}
