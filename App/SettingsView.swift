import SwiftUI
import Charts
import WidgetKit
import AVFoundation
import AudioToolbox
import UniformTypeIdentifiers

enum SleepChartRange: String, CaseIterable, Identifiable {
    case week = "7T"
    case month = "30T"
    case year = "Jahr"

    var id: String { rawValue }

    var days: Int {
        switch self {
        case .week: return 7
        case .month: return 30
        case .year: return 365
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: SleepStore
    @State private var chartRange: SleepChartRange = .week
    @State private var showResetAlert = false
    @State private var showClearHistoryAlert = false
    @State private var showAdvancedParams = false
    @State private var showSoundImporter = false
    @State private var soundImportError: String?
    @State private var previewPlayer: AVAudioPlayer?

    private var filteredSessions: [SleepSession] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -chartRange.days, to: Date()) ?? Date()
        return store.sessions
            .filter { $0.bedtime >= cutoff }
            .sorted { $0.bedtime < $1.bedtime }
    }

    private var averageSleepHours: Double {
        guard !filteredSessions.isEmpty else { return 0 }
        let total = filteredSessions.reduce(0.0) { $0 + $1.sleepDurationHours }
        return total / Double(filteredSessions.count)
    }

    var body: some View {
        NavigationStack {
            List {
                // 1. Apple Health Style Sleep Chart
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        Picker("Zeitraum", selection: $chartRange) {
                            ForEach(SleepChartRange.allCases) { range in
                                Text(range.rawValue).tag(range)
                            }
                        }
                        .pickerStyle(.segmented)

                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Ø Schlafdauer")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(formatHours(averageSleepHours))
                                    .font(.title2.bold())
                            }
                            Spacer()
                            Text("\(filteredSessions.count) Nächte")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if filteredSessions.isEmpty {
                            ContentUnavailableView(
                                "Noch keine Schlafdaten",
                                systemImage: "chart.bar.xaxis",
                                description: Text("Sobald du deinen ersten Wecker stellst, siehst du hier deinen Schlafverlauf.")
                            )
                            .frame(height: 180)
                        } else {
                            Chart(filteredSessions) { session in
                                BarMark(
                                    x: .value("Datum", session.bedtime, unit: chartRange == .year ? .month : .day),
                                    y: .value("Stunden", session.sleepDurationHours)
                                )
                                .foregroundStyle(barColor(for: session))
                                .cornerRadius(6)
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading) { value in
                                    AxisGridLine()
                                    AxisValueLabel {
                                        if let hours = value.as(Double.self) {
                                            Text("\(Int(hours))h")
                                        }
                                    }
                                }
                            }
                            .frame(height: 190)
                        }
                    }
                    .padding(.vertical, 6)
                } header: {
                    Text("Schlafverlauf")
                }

                // 2. Ringtone Selection & Custom Sound Import
                Section {
                    Button {
                        store.parameters.customSoundFileName = nil
                        store.parameters.customSoundDisplayName = nil
                        playSystemPreview()
                    } label: {
                        HStack {
                            Image(systemName: "bell.fill")
                                .foregroundStyle(.indigo)
                            Text("System-Standard (iOS Weckton)")
                                .foregroundStyle(.primary)
                            Spacer()
                            if store.parameters.customSoundFileName == nil {
                                Image(systemName: "checkmark")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.indigo)
                            }
                        }
                    }

                    if let customName = store.parameters.customSoundDisplayName,
                       let customFile = store.parameters.customSoundFileName {
                        HStack {
                            Button {
                                playCustomPreview(fileName: customFile)
                            } label: {
                                HStack {
                                    Image(systemName: "speaker.wave.2.fill")
                                        .foregroundStyle(.mint)
                                    Text(customName)
                                        .foregroundStyle(.primary)
                                }
                            }
                            Spacer()
                            Image(systemName: "checkmark")
                                .fontWeight(.semibold)
                                .foregroundStyle(.indigo)
                        }
                    }

                    Button {
                        showSoundImporter = true
                    } label: {
                        Label("Eigenen Weckton aus Dateien wählen…", systemImage: "folder.badge.plus")
                    }

                    if let soundImportError {
                        Text(soundImportError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                } header: {
                    Text("Weckton (Antippen für Hörprobe)")
                } footer: {
                    Text("Du kannst jede eigene .mp3-, .m4a- oder .wav-Datei aus deiner iPhone-Dateien-App als Weckton importieren.")
                }

                // 3. Manageable Sleep History
                Section {
                    if store.sessions.isEmpty {
                        Text("Noch keine Nächte erfasst.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.sessions.prefix(15)) { session in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(session.bedtime, format: .dateTime.day().month().weekday(.abbreviated))
                                        .font(.subheadline.weight(.medium))
                                    Text("\(formatHours(session.sleepDurationHours)) • \(session.completedCycles) Zyklen")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let rating = session.morningRating,
                                   let mood = MorningMood(rawValue: rating) {
                                    Text("\(mood.emoji) \(mood.label)")
                                        .font(.caption)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.indigo.opacity(0.2), in: Capsule())
                                }
                            }
                        }
                        .onDelete { offsets in
                            store.deleteSessions(at: offsets)
                        }

                        Button("Gesamten Verlauf löschen", role: .destructive) {
                            showClearHistoryAlert = true
                        }
                    }
                } header: {
                    Text("Letzte Nächte (wischen zum Löschen)")
                }

                // 4. Collapsible Adaptive Parameters
                Section {
                    DisclosureGroup("Feintuning & Parameter", isExpanded: $showAdvancedParams) {
                        VStack(alignment: .leading) {
                            HStack {
                                Text("Einschlafzeit")
                                Spacer()
                                Text("\(Int(store.parameters.onsetLatencyMinutes)) Min")
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $store.parameters.onsetLatencyMinutes, in: 3...30, step: 1)
                        }

                        VStack(alignment: .leading) {
                            HStack {
                                Text("Zykluslänge")
                                Spacer()
                                Text("\(Int(store.parameters.cycleLengthMinutes)) Min")
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $store.parameters.cycleLengthMinutes, in: 75...110, step: 1)
                        }

                        VStack(alignment: .leading) {
                            HStack {
                                Text("Aufwach-Toleranz")
                                Spacer()
                                Text("\(Int(store.parameters.toleranceMinutes)) Min")
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $store.parameters.toleranceMinutes, in: 0...35, step: 1)
                        }

                        Button("Lernwerte zurücksetzen", role: .destructive) {
                            showResetAlert = true
                        }
                    }
                }
            }
            .navigationTitle("Statistik & Setup")
            .onChange(of: store.parameters) { _, _ in
                WidgetCenter.shared.reloadAllTimelines()
            }
            .alert("Lernwerte zurücksetzen?", isPresented: $showResetAlert) {
                Button("Abbrechen", role: .cancel) {}
                Button("Zurücksetzen", role: .destructive) {
                    store.resetAdaptiveParameters()
                    WidgetCenter.shared.reloadAllTimelines()
                }
            } message: {
                Text("Einschlafzeit (10 Min), Zyklus (90 Min) und Toleranz (20 Min) werden auf die Standardwerte zurückgesetzt.")
            }
            .alert("Verlauf komplett löschen?", isPresented: $showClearHistoryAlert) {
                Button("Abbrechen", role: .cancel) {}
                Button("Löschen", role: .destructive) {
                    store.clearAllSessions()
                }
            } message: {
                Text("Alle gespeicherten Schlaf-Einträge werden unwiderruflich entfernt.")
            }
            .fileImporter(
                isPresented: $showSoundImporter,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: false
            ) { result in
                handleSoundImport(result)
            }
        }
    }

    private func barColor(for session: SleepSession) -> Color {
        guard let rating = session.morningRating else { return .indigo }
        return rating >= 4 ? .mint : (rating <= 2 ? .orange : .indigo)
    }

    private func formatHours(_ hours: Double) -> String {
        let totalMins = Int((hours * 60).rounded())
        return "\(totalMins / 60)h \(String(format: "%02d", totalMins % 60))m"
    }

    private func playSystemPreview() {
        previewPlayer?.stop()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        AudioServicesPlaySystemSound(1005)
    }

    private func playCustomPreview(fileName: String) {
        previewPlayer?.stop()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        guard let soundsDir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first?.appendingPathComponent("Sounds") else {
            return
        }
        let url = soundsDir.appendingPathComponent(fileName)
        previewPlayer = try? AVAudioPlayer(contentsOf: url)
        previewPlayer?.play()
    }

    private func handleSoundImport(_ result: Result<[URL], Error>) {
        soundImportError = nil
        switch result {
        case .failure(let error):
            soundImportError = error.localizedDescription
        case .success(let urls):
            guard let sourceURL = urls.first else { return }
            let didStart = sourceURL.startAccessingSecurityScopedResource()
            defer {
                if didStart { sourceURL.stopAccessingSecurityScopedResource() }
            }
            do {
                let libraryDir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
                let soundsDir = libraryDir.appendingPathComponent("Sounds", isDirectory: true)
                try FileManager.default.createDirectory(at: soundsDir, withIntermediateDirectories: true)

                let ext = sourceURL.pathExtension.isEmpty ? "m4a" : sourceURL.pathExtension
                let destFileName = "custom_alarm.\(ext)"
                let destURL = soundsDir.appendingPathComponent(destFileName)

                if FileManager.default.fileExists(atPath: destURL.path) {
                    try FileManager.default.removeItem(at: destURL)
                }
                try FileManager.default.copyItem(at: sourceURL, to: destURL)

                store.parameters.customSoundFileName = destFileName
                store.parameters.customSoundDisplayName = sourceURL.deletingPathExtension().lastPathComponent
                playCustomPreview(fileName: destFileName)
            } catch {
                soundImportError = "Import fehlgeschlagen: \(error.localizedDescription)"
            }
        }
    }
}
