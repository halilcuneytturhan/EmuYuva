import SwiftUI
import WidgetKit

// Veriyi uygulama yazar: lib/services/home_widget.dart -> AppDelegate -> App Group.

struct YuvaTask: Decodable {
  let title: String
  let due: String  // yyyy-MM-dd
  let anyone: Bool
}

struct YuvaData: Decodable {
  let state: String  // ok | locked | signedOut
  let top: String?
  let bottom: String?
  let tasks: [YuvaTask]

  static let signedOut = YuvaData(state: "signedOut", top: nil, bottom: nil, tasks: [])

  static func load() -> YuvaData {
    guard let json = UserDefaults(suiteName: "group.com.emuyuva.app")?.string(forKey: "widget"),
      let data = try? JSONDecoder().decode(YuvaData.self, from: Data(json.utf8))
    else { return signedOut }
    return data
  }
}

struct YuvaEntry: TimelineEntry {
  let date: Date
  let data: YuvaData

  /// Bugünün ve gecikenlerin listesi. Tarihler yyyy-MM-dd olduğu için yazı sırası tarih sırasıdır.
  var today: [YuvaTask] {
    let f = DateFormatter()
    f.calendar = Calendar(identifier: .gregorian)
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    let day = f.string(from: date)
    return data.tasks.filter { $0.due <= day }
  }
}

struct YuvaProvider: TimelineProvider {
  private let sample = YuvaData(
    state: "ok", top: nil, bottom: nil,
    tasks: [
      YuvaTask(title: "Çöpü çıkar", due: "2000-01-01", anyone: false),
      YuvaTask(title: "Çiçekleri sula", due: "2000-01-01", anyone: false),
      YuvaTask(title: "Market", due: "2000-01-01", anyone: true),
    ])

  func placeholder(in context: Context) -> YuvaEntry { YuvaEntry(date: Date(), data: sample) }

  func getSnapshot(in context: Context, completion: @escaping (YuvaEntry) -> Void) {
    completion(YuvaEntry(date: Date(), data: context.isPreview ? sample : .load()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<YuvaEntry>) -> Void) {
    let data = YuvaData.load()
    let now = Date()
    let calendar = Calendar.current
    // Uygulama açılmasa da gece yarısı liste yeni güne geçsin.
    let midnights = (1...6).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }
    completion(Timeline(entries: ([now] + midnights).map { YuvaEntry(date: $0, data: data) }, policy: .atEnd))
  }
}

extension Color {
  init(hex: String?, fallback: UInt32) {
    let v = hex.flatMap { UInt32($0, radix: 16) } ?? fallback
    self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
  }
  static let yuvaGold = Color(hex: nil, fallback: 0xF2B233)
  static let yuvaCream = Color(hex: nil, fallback: 0xF6E7C9)
}

struct YuvaWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: YuvaEntry

  private var background: LinearGradient {
    LinearGradient(
      colors: [Color(hex: entry.data.top, fallback: 0x7A1636), Color(hex: entry.data.bottom, fallback: 0x440820)],
      startPoint: .topLeading, endPoint: .bottomTrailing)
  }

  var body: some View {
    if #available(iOS 17.0, *) {
      content.containerBackground(for: .widget) { background }
    } else {
      content.padding(16).background(background)
    }
  }

  private var content: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text("Bugün").font(.system(size: 17, weight: .heavy)).foregroundColor(.yuvaGold)
        Spacer(minLength: 4)
        if entry.data.state == "ok" && !entry.today.isEmpty {
          Text("\(entry.today.count)").font(.system(size: 17, weight: .heavy)).foregroundColor(.yuvaCream)
        } else {
          Image(systemName: "house.fill").font(.system(size: 14)).foregroundColor(.yuvaGold)
        }
      }
      if entry.data.state == "locked" {
        note("Widget, EmuYuva Aile planında.")
      } else if entry.data.state != "ok" {
        note("İşlerini görmek için EmuYuva'yı aç.")
      } else if entry.today.isEmpty {
        note("Bugün iş yok.")
      } else {
        list
      }
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private var list: some View {
    // Sığmayan iş varsa son satır onların sayısını gösterir.
    let rows = 4
    let extra = entry.today.count > rows
    let shown = Array(entry.today.prefix(extra ? rows - 1 : rows))
    return VStack(alignment: .leading, spacing: 6) {
      ForEach(shown.indices, id: \.self) { i in
        HStack(spacing: 7) {
          Circle().strokeBorder(Color.yuvaGold, lineWidth: 2).frame(width: 13, height: 13)
          Text(shown[i].title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
          if family != .systemSmall && shown[i].anyone {
            Spacer(minLength: 4)
            Text("Kim isterse").font(.system(size: 12)).opacity(0.75).lineLimit(1)
          }
        }
      }
      if extra {
        Text("ve \(entry.today.count - shown.count) iş daha").font(.system(size: 12, weight: .medium)).opacity(0.75)
      }
    }
    .foregroundColor(.yuvaCream)
  }

  private func note(_ text: String) -> some View {
    Text(text).font(.system(size: 14, weight: .semibold)).foregroundColor(.yuvaCream)
  }
}

@main
struct YuvaWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "YuvaWidget", provider: YuvaProvider()) { YuvaWidgetView(entry: $0) }
      .configurationDisplayName("Bugünün işleri")
      .description("Bugün yapacakların ana ekranında.")
      .supportedFamilies([.systemSmall, .systemMedium])
  }
}
