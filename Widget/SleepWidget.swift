import WidgetKit
import SwiftUI
import AlarmKit

struct SleepEntry: TimelineEntry {
    let date: Date
    let prediction: SleepCalculationResult
    let activeAlarmWakeTime: Date?
    let activeAlarmMode: ActiveAlarmMode?
}

struct SleepTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> SleepEntry {
        let store = SleepStore()
        return SleepEntry(
            date: Date(),
            prediction: store.currentPrediction(),
            activeAlarmWakeTime: store.activeAlarmWakeTime,
            activeAlarmMode: store.activeAlarmMode
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (SleepEntry) -> Void) {
        let store = SleepStore()
        completion(SleepEntry(
            date: Date(),
            prediction: store.currentPrediction(),
            activeAlarmWakeTime: store.activeAlarmWakeTime,
            activeAlarmMode: store.activeAlarmMode
        ))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SleepEntry>) -> Void) {
        let store = SleepStore()
        let now = Date()
        var activeWake = store.activeAlarmWakeTime.flatMap { $0 > now ? $0 : nil }
        var activeMode = activeWake != nil ? (store.activeAlarmMode ?? .sleep) : nil

        // Fallback: query AlarmKit directly in case App Groups are not shared (e.g. Personal Team)
        if activeWake == nil, let alarms = try? AlarmManager.shared.alarms {
            for alarm in alarms {
                if case .fixed(let fireDate) = alarm.schedule, fireDate > now {
                    activeWake = fireDate
                    activeMode = fireDate.timeIntervalSince(now) <= 130 * 60 ? .powerNap : .sleep
                    break
                }
            }
        }

        var entries: [SleepEntry] = []

        // Refresh every 15 minutes over the next 3 hours so the displayed wake time stays accurate.
        for offset in stride(from: 0, through: 180, by: 15) {
            let entryDate = Calendar.current.date(byAdding: .minute, value: offset, to: now) ?? now
            let prediction = store.currentPrediction(now: entryDate)
            let stillActive = activeWake.flatMap { $0 > entryDate ? $0 : nil }
            entries.append(SleepEntry(
                date: entryDate,
                prediction: prediction,
                activeAlarmWakeTime: stillActive,
                activeAlarmMode: stillActive != nil ? activeMode : nil
            ))
        }

        let nextRefresh = Calendar.current.date(byAdding: .hour, value: 3, to: now) ?? now
        completion(Timeline(entries: entries, policy: .after(nextRefresh)))
    }
}

struct SleepWidgetEntryView: View {
    var entry: SleepEntry
    @Environment(\.widgetFamily) var family

    private let sleepNowURL = URL(string: "sleepcyclealarm://sleep-now")!

    private var activeTimeString: String? {
        guard let active = entry.activeAlarmWakeTime else { return nil }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: active)
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
                    .widgetURL(sleepNowURL)
            case .systemMedium:
                mediumView
            case .accessoryRectangular:
                lockScreenRectangular
            case .accessoryCircular:
                lockScreenCircular
            case .accessoryInline:
                lockScreenInline
            default:
                smallView
            }
        }
        .containerBackground(for: .widget) {
            if family == .systemSmall || family == .systemMedium {
                LinearGradient(
                    colors: entry.activeAlarmWakeTime != nil
                        ? [Color(red: 0.06, green: 0.18, blue: 0.14), Color(red: 0.09, green: 0.12, blue: 0.24)]
                        : [Color(red: 0.08, green: 0.09, blue: 0.18), Color(red: 0.14, green: 0.15, blue: 0.30)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }

    // MARK: - Home Screen Widgets

    private var activeMode: ActiveAlarmMode {
        entry.activeAlarmMode ?? .sleep
    }

    private var activeAccent: Color {
        activeMode == .powerNap ? .mint : .green
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let activeTime = activeTimeString {
                Label(activeMode.shortLabel, systemImage: activeMode.systemImage)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(activeAccent)

                Spacer()

                Text(activeTime)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text("\(activeMode.shortLabel)-Wecker aktiv")
                    .font(.caption2)
                    .foregroundStyle(activeAccent.opacity(0.9))
            } else {
                Label("Wecker", systemImage: "moon.stars.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.indigo)

                Spacer()

                Text(entry.prediction.formattedWakeTime)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text("\(entry.prediction.completedCycles) Zyklen • \(entry.prediction.formattedSleepDuration)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Text("Tippen: Jetzt schlafen")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.mint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var mediumView: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                if let activeTime = activeTimeString {
                    Label("\(activeMode.shortLabel) aktiv", systemImage: activeMode.systemImage)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(activeAccent)

                    Text(activeTime)
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text(activeMode == .powerNap ? "Kurze Erholung!" : "Gute Nacht!")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Label("Optimaler Wecker", systemImage: "moon.stars.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.indigo)

                    Text(entry.prediction.formattedWakeTime)
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text("\(entry.prediction.completedCycles) Zyklen • \(entry.prediction.formattedSleepDuration)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if activeTimeString == nil {
                Link(destination: sleepNowURL) {
                    VStack(spacing: 6) {
                        Image(systemName: "moon.zzz.fill")
                            .font(.title2)
                        Text("Jetzt\nschlafen")
                            .font(.caption.weight(.bold))
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.white)
                    .frame(width: 90, height: 90)
                    .background(Color.indigo, in: RoundedRectangle(cornerRadius: 18))
                }
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.green)
                    .padding(.trailing, 8)
            }
        }
    }

    // MARK: - Lock Screen Widgets

    private var lockScreenRectangular: some View {
        HStack(spacing: 10) {
            Image(systemName: activeTimeString != nil ? activeMode.systemImage : "moon.stars.fill")
                .font(.title2)
                .widgetAccentable()

            VStack(alignment: .leading, spacing: 2) {
                if let activeTime = activeTimeString {
                    Text(activeMode.badgeTitle)
                        .font(.caption2.weight(.bold))
                        .widgetAccentable()
                    Text("\(activeTime) Uhr")
                        .font(.headline.weight(.bold))
                } else {
                    Text("Schlafzyklus")
                        .font(.caption2.weight(.semibold))
                    Text("Wecker: \(entry.prediction.formattedWakeTime)")
                        .font(.headline.weight(.bold))
                }
            }
            Spacer()
        }
    }

    private var lockScreenCircular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: activeTimeString != nil ? activeMode.systemImage : "moon.fill")
                    .font(.caption)
                Text(activeTimeString ?? entry.prediction.formattedWakeTime)
                    .font(.caption2.weight(.bold))
                    .minimumScaleFactor(0.7)
            }
        }
    }

    private var lockScreenInline: some View {
        if let activeTime = activeTimeString {
            Label("\(activeMode.shortLabel): \(activeTime)", systemImage: activeMode.systemImage)
        } else {
            Label("Schlaf: \(entry.prediction.formattedWakeTime)", systemImage: "moon.stars.fill")
        }
    }
}

@main
struct SleepWidget: Widget {
    let kind: String = "SleepCycleWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SleepTimelineProvider()) { entry in
            SleepWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Schlafzyklus-Wecker")
        .description("Zeigt deinen aktiven Wecker oder die optimale Weckzeit auf Home- & Sperrbildschirm.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryRectangular,
            .accessoryCircular,
            .accessoryInline
        ])
    }
}
