import SwiftUI
import WidgetKit

private struct LoggingEntry: TimelineEntry {
  let date: Date
}

private struct LoggingProvider: TimelineProvider {
  func placeholder(in context: Context) -> LoggingEntry {
    LoggingEntry(date: .now)
  }

  func getSnapshot(in context: Context, completion: @escaping (LoggingEntry) -> Void) {
    completion(LoggingEntry(date: .now))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<LoggingEntry>) -> Void) {
    completion(Timeline(entries: [LoggingEntry(date: .now)], policy: .never))
  }
}

private enum LoggingAction: String, CaseIterable {
  case talk, scan, type

  var title: String { rawValue.capitalized }

  var symbol: String {
    switch self {
    case .talk: "waveform"
    case .scan: "viewfinder"
    case .type: "text.bubble"
    }
  }

  var destination: URL {
    URL(string: "nutrient://log/\(rawValue)")!
  }

  var accessibilityLabel: String {
    switch self {
    case .talk: "Open Nutrient to speak a meal"
    case .scan: "Open Nutrient to scan food"
    case .type: "Open Nutrient to type a meal"
    }
  }
}

private struct LoggingWidgetView: View {
  @Environment(\.widgetFamily) private var family

  var body: some View {
    Group {
      if family == .systemSmall {
        VStack(alignment: .leading, spacing: 12) {
          Spacer(minLength: 0)
          Image(systemName: "plus")
            .font(.system(size: 28, weight: .medium))
            .foregroundStyle(Color("FieldFern"))
            .widgetAccentable()
          Text("Log food")
            .font(.custom("InstrumentSans-SemiBold", size: 20, relativeTo: .title3))
            .foregroundStyle(Color("FieldInk"))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(URL(string: "nutrient://log"))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Open Nutrient to log food")
      } else {
        methods
      }
    }
    .containerBackground(Color("FieldBackground"), for: .widget)
  }

  private var methods: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        ForEach(LoggingAction.allCases, id: \.self) { action in
          Link(destination: action.destination) {
            VStack(spacing: 8) {
              Image(systemName: action.symbol)
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(Color("FieldFern"))
                .widgetAccentable()
              Text(action.title)
                .font(.custom("InstrumentSans-Medium", size: 15, relativeTo: .subheadline))
                .foregroundStyle(Color("FieldInk"))
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(Color("FieldSurface"), in: RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
          }
          .accessibilityLabel(action.accessibilityLabel)
        }
      }
    }
  }
}

@main
struct NutrientLoggingWidget: Widget {
  let kind = "NutrientLoggingWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: LoggingProvider()) { _ in
      LoggingWidgetView()
    }
    .configurationDisplayName("Log food")
    .description("Open Talk, Scan or Type in Nutrient.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

#Preview(as: .systemMedium) {
  NutrientLoggingWidget()
} timeline: {
  LoggingEntry(date: .now)
}

#Preview(as: .systemSmall) {
  NutrientLoggingWidget()
} timeline: {
  LoggingEntry(date: .now)
}
