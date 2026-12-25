import AppIntents

#if !WIDGET_EXTENSION
import UIKit
#endif

/// Lets the small widget have more than one button. Apple only supports links
/// inside medium and larger widgets; a small one gets a single `widgetURL`.
/// (iOS 27 does follow them, but that isn't documented.) Buttons that run an
/// intent are supported in every size from iOS 17.
///
/// With `openAppWhenRun` iOS opens the app and runs `perform` inside it, which
/// is why this file belongs to both targets. `OpenURLIntent` on its own fails:
/// "There is no metadata for OpenURLIntent".
@available(iOS 17.0, *)
struct OpenQuickActionIntent: AppIntent {
  static let title: LocalizedStringResource = "Open a quick action"
  static let openAppWhenRun = true
  // Only for the widget: not listed in Shortcuts or Spotlight.
  static let isDiscoverable = false

  @Parameter(title: "Action")
  var action: String

  init() {}

  init(_ action: QuickAction) {
    self.action = action.rawValue
  }

  @MainActor
  func perform() async throws -> some IntentResult {
    #if !WIDGET_EXTENSION
    // The app opens its own link, so it arrives the same way as every other.
    if let action = QuickAction(rawValue: action) {
      await UIApplication.shared.open(action.url)
    }
    #endif
    return .result()
  }
}
