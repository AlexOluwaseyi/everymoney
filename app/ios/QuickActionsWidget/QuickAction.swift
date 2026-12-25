import Foundation

/// What the widget's buttons do. Compiled into both the app and the widget,
/// because a button on the small widget is an intent that runs in the app.
///
/// The links are shared with the Android widget and handled in Dart.
enum QuickAction: String, CaseIterable, Identifiable {
  case expense, income, investment

  static let openAppURL = URL(string: "everydaymo://app/records")!

  var id: String { rawValue }

  var url: URL {
    switch self {
    case .expense: return URL(string: "everydaymo://app/entry/new?kind=expense")!
    case .income: return URL(string: "everydaymo://app/entry/new?kind=income")!
    case .investment: return URL(string: "everydaymo://app/more/investments?add=1")!
    }
  }
}
