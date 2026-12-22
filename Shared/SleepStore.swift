import Foundation
import AlarmKit

/// Persists settings and sleep history in an App Group container so both the App and Widget share state.
final class SleepStore: ObservableObject {
    static let appGroupID = "group.com.julimac.sleepcyclealarm"

    @Published var parameters: SleepParameters {
        didSet { save() }
    }
    @Published var deadlines: [Weekday: WeekdayDeadline] {
        didSet { save() }
    }
    @Published var sessions: [SleepSession] {
        didSet { save() }
    }
    @Published var activeAlarmID: UUID? {
        didSet { save() }
    }
    @Published var activeAlarmWakeTime: Date? {
        didSet { save() }
    }
    @Published var activeAlarmMode: ActiveAlarmMode? {
        didSet { save() }
    }

    private let defaults: UserDefaults
    private let parametersKey = "sleep_parameters_v1"
    private let deadlinesKey = "weekday_deadlines_v1"
    private let sessionsKey = "sleep_sessions_v1"
    private let activeAlarmIDKey = "active_alarm_id_v1"
    private let activeAlarmWakeTimeKey = "active_alarm_wake_time_v1"
    private let activeAlarmModeKey = "active_alarm_mode_v1"

    init(userDefaults: UserDefaults? = UserDefaults(suiteName: SleepStore.appGroupID)) {
        self.defaults = userDefaults ?? .standard

        if let data = defaults.data(forKey: parametersKey),
           let decoded = try? JSONDecoder().decode(SleepParameters.self, from: data) {
            self.parameters = decoded
        } else {
            self.parameters = SleepParameters()
        }

        if let data = defaults.data(forKey: deadlinesKey),
           let decoded = try? JSONDecoder().decode([Int: WeekdayDeadline].self, from: data) {
            var mapped: [Weekday: WeekdayDeadline] = [:]
            for (key, value) in decoded {
                if let weekday = Weekday(rawValue: key) {
                    mapped[weekday] = value
                }
            }
            self.deadlines = mapped
        } else {
            self.deadlines = Self.defaultDeadlines()
        }

        if let data = defaults.data(forKey: sessionsKey),
           let decoded = try? JSONDecoder().decode([SleepSession].self, from: data) {
            self.sessions = decoded
        } else {
            self.sessions = []
        }

        if let idString = defaults.string(forKey: activeAlarmIDKey),
           let uuid = UUID(uuidString: idString) {
            self.activeAlarmID = uuid
        } else {
            self.activeAlarmID = nil
        }

        if let wakeTimestamp = defaults.object(forKey: activeAlarmWakeTimeKey) as? TimeInterval {
            let date = Date(timeIntervalSince1970: wakeTimestamp)
            self.activeAlarmWakeTime = date > Date() ? date : nil
        } else {
            self.activeAlarmWakeTime = nil
        }

        if let modeRaw = defaults.string(forKey: activeAlarmModeKey),
           let mode = ActiveAlarmMode(rawValue: modeRaw),
           self.activeAlarmWakeTime != nil {
            self.activeAlarmMode = mode
        } else {
            self.activeAlarmMode = nil
        }
    }

    static func defaultDeadlines() -> [Weekday: WeekdayDeadline] {
        [
            .monday: .defaultWorkday,
            .tuesday: .defaultWorkday,
            .wednesday: .defaultWorkday,
            .thursday: .defaultWorkday,
            .friday: .defaultWorkday,
            .saturday: .defaultWeekend,
            .sunday: .defaultWeekend
        ]
    }

    func currentPrediction(now: Date = Date()) -> SleepCalculationResult {
        let deadline = SleepCalculator.nextDeadline(from: now, deadlines: deadlines)
        return SleepCalculator.calculateOptimalWakeTime(bedtime: now, deadline: deadline, parameters: parameters)
    }

    func recordBedtime(now: Date = Date()) -> SleepCalculationResult {
        let result = currentPrediction(now: now)
        let session = SleepSession(
            id: UUID(),
            bedtime: result.bedtime,
            estimatedSleepStart: result.estimatedSleepStart,
            plannedWakeTime: result.wakeTime,
            deadline: result.deadline,
            completedCycles: result.completedCycles,
            usedToleranceWindow: result.usedToleranceWindow,
            morningRating: nil,
            isFeedbackDismissed: false
        )
        sessions.insert(session, at: 0)
        if sessions.count > 365 {
            sessions = Array(sessions.prefix(365))
        }
        return result
    }

    var pendingFeedbackSession: SleepSession? {
        guard let latest = sessions.first,
              latest.morningRating == nil,
              !latest.isFeedbackDismissed,
              latest.completedCycles >= 1,
              Date() >= latest.plannedWakeTime.addingTimeInterval(-15 * 60) else {
            return nil
        }
        return latest
    }

    func submitFeedback(for sessionID: UUID, mood: MorningMood) {
        guard let index = sessions.firstIndex(where: { $0.id == sessionID }) else { return }
        sessions[index].morningRating = mood.rawValue
        var updatedParams = parameters
        SleepCalculator.applyFeedback(
            to: &updatedParams,
            session: sessions[index],
            mood: mood
        )
        parameters = updatedParams
    }

    func dismissFeedback(for sessionID: UUID) {
        guard let index = sessions.firstIndex(where: { $0.id == sessionID }) else { return }
        sessions[index].isFeedbackDismissed = true
    }

    func deleteSessions(at offsets: IndexSet) {
        sessions.remove(atOffsets: offsets)
    }

    func clearAllSessions() {
        sessions.removeAll()
    }

    @MainActor
    func activateSleepAlarm(now: Date = Date()) async throws -> SleepCalculationResult {
        let result = recordBedtime(now: now)
        let newID = try await NativeAlarmManager.scheduleAlarm(
            wakeTime: result.wakeTime,
            customSoundFileName: parameters.customSoundFileName,
            existingAlarmID: activeAlarmID
        )
        activeAlarmID = newID
        activeAlarmWakeTime = result.wakeTime
        activeAlarmMode = .sleep
        return result
    }

    @MainActor
    func syncActiveAlarmState() {
        guard let activeAlarmID else {
            activeAlarmWakeTime = nil
            activeAlarmMode = nil
            return
        }
        if !NativeAlarmManager.isAlarmActive(id: activeAlarmID) {
            self.activeAlarmID = nil
            self.activeAlarmWakeTime = nil
            self.activeAlarmMode = nil
        }
    }

    @MainActor
    func startObservingSystemAlarms() {
        guard AlarmManager.shared.authorizationState == .authorized else { return }
        Task.detached { [weak self] in
            for await alarms in AlarmManager.shared.alarmUpdates {
                await MainActor.run {
                    guard let self, let currentID = self.activeAlarmID else { return }
                    if !alarms.contains(where: { $0.id == currentID }) {
                        self.activeAlarmID = nil
                        self.activeAlarmWakeTime = nil
                        self.activeAlarmMode = nil
                    }
                }
            }
        }
    }

    @MainActor
    func activatePowerNap(sleepMinutes: Int, now: Date = Date()) async throws -> Date {
        let totalMinutes = Double(sleepMinutes) + parameters.onsetLatencyMinutes
        let wakeTime = now.addingTimeInterval(totalMinutes * 60)
        let newID = try await NativeAlarmManager.scheduleAlarm(
            wakeTime: wakeTime,
            title: "Power-Nap (\(sleepMinutes) Min)",
            customSoundFileName: parameters.customSoundFileName,
            existingAlarmID: activeAlarmID
        )
        activeAlarmID = newID
        activeAlarmWakeTime = wakeTime
        activeAlarmMode = .powerNap
        return wakeTime
    }

    @MainActor
    func deactivateSleepAlarm() {
        if let activeAlarmID {
            try? NativeAlarmManager.cancelAlarm(id: activeAlarmID)
        }
        // Remove the cancelled session if it hasn't reached wake-up time yet
        if let latest = sessions.first,
           latest.morningRating == nil,
           Date() < latest.plannedWakeTime.addingTimeInterval(-15 * 60) {
            sessions.removeFirst()
        }
        activeAlarmID = nil
        activeAlarmWakeTime = nil
        activeAlarmMode = nil
    }

    func resetAdaptiveParameters() {
        parameters = SleepParameters()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(parameters) {
            defaults.set(data, forKey: parametersKey)
        }
        let rawDeadlines = Dictionary(uniqueKeysWithValues: deadlines.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(rawDeadlines) {
            defaults.set(data, forKey: deadlinesKey)
        }
        if let data = try? JSONEncoder().encode(sessions) {
            defaults.set(data, forKey: sessionsKey)
        }
        if let activeAlarmID {
            defaults.set(activeAlarmID.uuidString, forKey: activeAlarmIDKey)
        } else {
            defaults.removeObject(forKey: activeAlarmIDKey)
        }
        if let activeAlarmWakeTime {
            defaults.set(activeAlarmWakeTime.timeIntervalSince1970, forKey: activeAlarmWakeTimeKey)
        } else {
            defaults.removeObject(forKey: activeAlarmWakeTimeKey)
        }
        if let activeAlarmMode {
            defaults.set(activeAlarmMode.rawValue, forKey: activeAlarmModeKey)
        } else {
            defaults.removeObject(forKey: activeAlarmModeKey)
        }
    }
}
