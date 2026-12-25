import SwiftUI
import WidgetKit

@main
struct EverydayMoWidgets: WidgetBundle {
  var body: some Widget {
    QuickActionsWidget()
    AddExpenseWidget()
    AddIncomeWidget()
    AddInvestmentWidget()
  }
}

/// All three actions, in every size.
struct QuickActionsWidget: Widget {
  /// Before iOS 17 a small widget is a single tap target, so three buttons on
  /// it would all do the same thing. There, the square choices are the
  /// one-action widgets below.
  private var families: [WidgetFamily] {
    if #available(iOS 17.0, *) {
      return [.systemSmall, .systemMedium, .systemLarge]
    }
    return [.systemMedium, .systemLarge]
  }

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "QuickActions", provider: StaticProvider()) { _ in
      QuickActionsView()
    }
    .configurationDisplayName("Quick actions")
    .description("Add an expense, income or an investment, or open EveryDay Mo.")
    .supportedFamilies(families)
    .contentMarginsDisabled()
  }
}

struct AddExpenseWidget: Widget {
  var body: some WidgetConfiguration { oneAction(.expense, "Record money you spent with one tap.") }
}

struct AddIncomeWidget: Widget {
  var body: some WidgetConfiguration { oneAction(.income, "Record money you received with one tap.") }
}

struct AddInvestmentWidget: Widget {
  var body: some WidgetConfiguration { oneAction(.investment, "Add an investment with one tap.") }
}

/// A square that is one big button. Works on every iOS version.
private func oneAction(_ action: QuickAction, _ description: LocalizedStringKey) -> some WidgetConfiguration {
  StaticConfiguration(kind: "QuickAction.\(action.rawValue)", provider: StaticProvider()) { _ in
    OneActionView(action: action)
  }
  .configurationDisplayName(action.title)
  .description(description)
  .supportedFamilies([.systemSmall])
  .contentMarginsDisabled()
}

/// The widgets show buttons only, never amounts, so there is nothing to refresh.
struct StaticProvider: TimelineProvider {
  struct Entry: TimelineEntry {
    let date: Date
  }

  func placeholder(in context: Context) -> Entry { Entry(date: Date()) }

  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
    completion(Entry(date: Date()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    completion(Timeline(entries: [Entry(date: Date())], policy: .never))
  }
}
