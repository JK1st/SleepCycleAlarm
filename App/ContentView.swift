import SwiftUI
import WidgetKit

struct ContentView: View {
    @EnvironmentObject var store: SleepStore
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView()
                .tabItem {
                    Label("Schlaf", systemImage: "moon.stars.fill")
                }
                .tag(0)

            WeekdayScheduleView()
                .tabItem {
                    Label("Wochentage", systemImage: "calendar")
                }
                .tag(1)

            SettingsView()
                .tabItem {
                    Label("Statistik", systemImage: "chart.bar.fill")
                }
                .tag(2)
        }
    }
}

struct HomeView: View {
    @EnvironmentObject var store: SleepStore
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let pending = store.pendingFeedbackSession {
                        MorningFeedbackCard(session: pending)
                    }

                    if let activeWakeTime = store.activeAlarmWakeTime {
                        ActiveAlarmHeroCard(
                            wakeTime: activeWakeTime,
                            mode: store.activeAlarmMode ?? .sleep
                        ) {
                            store.deactivateSleepAlarm()
                            WidgetCenter.shared.reloadAllTimelines()
                        }
                    } else {
                        TimelineView(.periodic(from: .now, by: 30)) { context in
                            let prediction = store.currentPrediction(now: context.date)
                            PredictionCard(prediction: prediction, soundLabel: store.parameters.activeSoundLabel) {
                                Task {
                                    do {
                                        errorMessage = nil
                                        _ = try await store.activateSleepAlarm(now: Date())
                                        WidgetCenter.shared.reloadAllTimelines()
                                    } catch {
                                        errorMessage = error.localizedDescription
                                    }
                                }
                            }

                            PowerNapCard(
                                now: context.date,
                                onsetLatencyMinutes: store.parameters.onsetLatencyMinutes
                            ) { minutes in
                                Task {
                                    do {
                                        errorMessage = nil
                                        _ = try await store.activatePowerNap(sleepMinutes: minutes, now: Date())
                                        WidgetCenter.shared.reloadAllTimelines()
                                    } catch {
                                        errorMessage = error.localizedDescription
                                    }
                                }
                            }
                        }
                    }

                    if let errorMessage {
                        HStack(spacing: 12) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                .padding()
            }
            .navigationTitle("Schlafzyklus-Wecker")
        }
    }
}

struct ActiveAlarmHeroCard: View {
    let wakeTime: Date
    let mode: ActiveAlarmMode
    let onCancel: () -> Void

    private var formattedTime: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: wakeTime)
    }

    private var accentColor: Color {
        mode == .powerNap ? .mint : .green
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            let remaining = max(0, Int(wakeTime.timeIntervalSince(context.date) / 60))
            let hours = remaining / 60
            let mins = remaining % 60

            VStack(spacing: 18) {
                HStack {
                    Label(mode.badgeTitle, systemImage: mode.systemImage)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(accentColor.opacity(0.2), in: Capsule())

                    Spacer()

                    Text("in \(hours)h \(String(format: "%02d", mins))m")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accentColor)
                }

                VStack(spacing: 6) {
                    Image(systemName: mode.systemImage)
                        .font(.system(size: 40))
                        .foregroundStyle(accentColor)
                        .symbolEffect(.pulse)

                    Text(formattedTime)
                        .font(.system(size: 62, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text(mode == .powerNap ? "Kurze Pause! Dein Power-Nap-Wecker ist aktiv." : "Gute Nacht! Dein Schlaf-Wecker ist gestellt.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)

                Button(role: .destructive, action: onCancel) {
                    Label("Wecker ausschalten", systemImage: "xmark.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red.opacity(0.85))
            }
            .padding(22)
            .background(
                LinearGradient(
                    colors: [accentColor.opacity(0.24), Color.indigo.opacity(0.22)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 24)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(accentColor.opacity(0.6), lineWidth: 1.5)
            )
        }
    }
}

struct PredictionCard: View {
    let prediction: SleepCalculationResult
    let soundLabel: String
    let onSleepNow: () -> Void

    private var deadlineFormatted: String {
        let f = DateFormatter()
        f.dateFormat = "EE, HH:mm"
        f.locale = Locale(identifier: "de_DE")
        return f.string(from: prediction.deadline)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Wenn du jetzt schläfst")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Deadline: \(deadlineFormatted)")
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.indigo.opacity(0.25), in: Capsule())
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(prediction.formattedWakeTime)
                    .font(.system(size: 54, weight: .bold, design: .rounded))
                Text("Uhr")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 14) {
                Label("\(prediction.completedCycles) Zyklen", systemImage: "waveform.path.ecg")
                Label(prediction.formattedSleepDuration, systemImage: "bed.double.fill")
                Label(soundLabel, systemImage: "speaker.wave.2.fill")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Button(action: onSleepNow) {
                Label("Jetzt schlafen & Wecker stellen", systemImage: "moon.zzz.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(.indigo)
        }
        .padding(20)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))
    }
}

struct PowerNapCard: View {
    let now: Date
    let onsetLatencyMinutes: Double
    let onStartNap: (Int) -> Void

    private func wakeTimeString(sleepMinutes: Int) -> String {
        let total = Double(sleepMinutes) + onsetLatencyMinutes
        let wake = now.addingTimeInterval(total * 60)
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: wake)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Power-Nap", systemImage: "bolt.fill")
                    .font(.headline)
                    .foregroundStyle(.mint)
                Spacer()
                Text("inkl. \(Int(onsetLatencyMinutes)) Min Einschlafzeit")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Button {
                    onStartNap(20)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("20 Min")
                            .font(.title3.bold())
                        Text("Vor Tiefschlaf")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text("Wecker: \(wakeTimeString(sleepMinutes: 20))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.mint)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)

                Button {
                    onStartNap(90)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("90 Min")
                            .font(.title3.bold())
                        Text("1 voller Zyklus")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text("Wecker: \(wakeTimeString(sleepMinutes: 90))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.indigo)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))
    }
}

struct MorningFeedbackCard: View {
    @EnvironmentObject var store: SleepStore
    let session: SleepSession

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Guten Morgen! Wie bist du gestartet?")
                    .font(.headline)
                Spacer()
                Button {
                    store.dismissFeedback(for: session.id)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("Feedback überspringen")
            }

            HStack(spacing: 8) {
                ForEach(MorningMood.allCases) { mood in
                    Button {
                        store.submitFeedback(for: session.id, mood: mood)
                        WidgetCenter.shared.reloadAllTimelines()
                    } label: {
                        VStack(spacing: 4) {
                            Text(mood.emoji)
                                .font(.title2)
                            Text(mood.label)
                                .font(.caption2.weight(.medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.white)
                    }
                }
            }
        }
        .padding(18)
        .background(Color.indigo.opacity(0.18), in: RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.indigo.opacity(0.4), lineWidth: 1)
        )
    }
}
