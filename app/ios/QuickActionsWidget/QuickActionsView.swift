import SwiftUI
import WidgetKit

struct QuickActionsView: View {
  @Environment(\.widgetFamily) private var family

  var body: some View {
    Group {
      switch family {
      case .systemSmall: small
      case .systemLarge: large
      default: medium
      }
    }
    // Anywhere that isn't a button opens the app.
    .widgetURL(QuickAction.openAppURL)
    .widgetSurface()
  }

  /// Four squares: the app itself, then the three actions.
  private var small: some View {
    VStack(spacing: 8) {
      HStack(spacing: 8) {
        VStack(spacing: 4) {
          Logo(size: 30)
          Text("Open").font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Open EveryDay Mo")
        .accessibilityAddTraits(.isButton)
        smallButton(.expense)
      }
      HStack(spacing: 8) {
        smallButton(.income)
        smallButton(.investment)
      }
    }
    .padding(12)
  }

  @ViewBuilder
  private func smallButton(_ action: QuickAction) -> some View {
    if #available(iOS 17.0, *) {
      Button(intent: OpenQuickActionIntent(action)) {
        Tile(action: action) {
          VStack(spacing: 4) {
            Symbol(action: action, font: .body, height: 22)
            Text(action.shortTitle).font(.caption2.weight(.semibold))
          }
          .padding(.horizontal, 4)
        }
      }
      .buttonStyle(.plain)
      .accessibilityLabel(action.title)
    }
  }

  private var medium: some View {
    VStack(spacing: 10) {
      Header()
      HStack(spacing: 10) {
        ForEach(QuickAction.allCases) { action in
          Link(destination: action.url) {
            Tile(action: action) {
              VStack(spacing: 6) {
                Symbol(action: action, font: .title3, height: 26)
                Text(action.shortTitle).font(.footnote.weight(.semibold))
              }
              .padding(.horizontal, 6)
            }
          }
          .accessibilityLabel(action.title)
        }
      }
    }
    .padding(14)
  }

  private var large: some View {
    VStack(spacing: 12) {
      Header()
      ForEach(QuickAction.allCases) { action in
        Link(destination: action.url) {
          Tile(action: action) {
            HStack(spacing: 14) {
              Image(systemName: action.symbol)
                .font(.title2.weight(.bold))
                .foregroundColor(action.color)
                .frame(width: 36)
              VStack(alignment: .leading, spacing: 2) {
                Text(action.title).font(.headline)
                Text(action.detail).font(.subheadline).foregroundColor(.secondary)
              }
              Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
          }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(action.title)
        .accessibilityAddTraits(.isLink)
      }
    }
    .padding(16)
  }
}

struct OneActionView: View {
  let action: QuickAction

  var body: some View {
    Tile(action: action) {
      VStack(spacing: 8) {
        Symbol(action: action, font: .largeTitle, height: 44)
        Text(action.title).font(.subheadline.weight(.semibold))
      }
      .padding(.horizontal, 8)
    }
    .padding(12)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(action.title)
    .accessibilityAddTraits(.isButton)
    .widgetURL(action.url)
    .widgetSurface()
  }
}

// MARK: - Pieces

private struct Header: View {
  var body: some View {
    HStack(spacing: 8) {
      Logo(size: 28)
      Text("EveryDay Mo").font(.headline).lineLimit(1).minimumScaleFactor(0.7)
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Open EveryDay Mo")
    .accessibilityAddTraits(.isButton)
  }
}

private struct Logo: View {
  let size: CGFloat

  var body: some View {
    image
      .frame(width: size, height: size)
      .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
  }

  @ViewBuilder
  private var image: some View {
    // Without this, a tinted home screen turns the logo into a plain square.
    if #available(iOS 18.0, *) {
      Image("Logo").resizable().widgetAccentedRenderingMode(.accentedDesaturated)
    } else {
      Image("Logo").resizable()
    }
  }
}

/// Every symbol gets the same height, so the labels under them line up.
private struct Symbol: View {
  let action: QuickAction
  let font: Font
  let height: CGFloat

  var body: some View {
    Image(systemName: action.symbol)
      .font(font.weight(.bold))
      .foregroundColor(action.color)
      .frame(height: height)
  }
}

/// A rounded button in the action's colour that fills the space it is given.
private struct Tile<Content: View>: View {
  let action: QuickAction
  @ViewBuilder let content: Content

  var body: some View {
    content
      .lineLimit(1)
      .minimumScaleFactor(0.6)
      .foregroundColor(.primary)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(
        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(action.color.opacity(0.15))
      )
      .contentShape(Rectangle())
  }
}

private extension View {
  /// Background, and a ceiling on text size: a widget can't grow to fit.
  @ViewBuilder
  func widgetSurface() -> some View {
    let content = dynamicTypeSize(...DynamicTypeSize.accessibility1)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      // Nothing here is private or still loading, so never show it greyed out.
      .unredacted()
    if #available(iOS 17.0, *) {
      content.containerBackground(Color.surface, for: .widget)
    } else {
      content.background(Color.surface)
    }
  }
}

// MARK: - Look (colours match app/lib/core/theme.dart)

extension QuickAction {
  var title: LocalizedStringKey {
    switch self {
    case .expense: return "Add expense"
    case .income: return "Add income"
    case .investment: return "Add investment"
    }
  }

  var shortTitle: LocalizedStringKey {
    switch self {
    case .expense: return "Expense"
    case .income: return "Income"
    case .investment: return "Invest"
    }
  }

  var detail: LocalizedStringKey {
    switch self {
    case .expense: return "Money you spent"
    case .income: return "Money you received"
    case .investment: return "Something you own"
    }
  }

  var symbol: String {
    switch self {
    case .expense: return "minus"
    case .income: return "plus"
    case .investment: return "chart.line.uptrend.xyaxis"
    }
  }

  var color: Color {
    switch self {
    case .expense: return Color(light: 0xE11D48, dark: 0xFB7185)
    case .income: return Color(light: 0x0E9F78, dark: 0x34D399)
    case .investment: return Color(light: 0x7C3AED, dark: 0xA78BFA)
    }
  }
}

private extension Color {
  static let surface = Color(light: 0xFBF8FF, dark: 0x1A1523)

  init(light: UInt32, dark: UInt32) {
    self.init(UIColor { traits in
      let hex = traits.userInterfaceStyle == .dark ? dark : light
      return UIColor(
        red: CGFloat(hex >> 16 & 0xFF) / 255,
        green: CGFloat(hex >> 8 & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: 1)
    })
  }
}

// MARK: - Previews

struct QuickActionsView_Previews: PreviewProvider {
  static var previews: some View {
    ForEach([WidgetFamily.systemSmall, .systemMedium, .systemLarge], id: \.self) { family in
      QuickActionsView().previewContext(WidgetPreviewContext(family: family))
    }
    OneActionView(action: .expense).previewContext(WidgetPreviewContext(family: .systemSmall))
  }
}
