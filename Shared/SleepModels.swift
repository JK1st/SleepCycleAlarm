import Foundation

/// Represents a single weekday (1 = Sunday ... 7 = Saturday, matching Calendar.component(.weekday)).
enum Weekday: Int, CaseIterable, Codable, Identifiable {
    case monday = 2
    case tuesday = 3
    case wednesday = 4
    case thursday = 5
    case friday = 6
    case saturday = 7
    case sunday = 1

    var id: Int { rawValue }

    var shortName: String {
        switch self {
        case .monday: return "Mo"
        case .tuesday: return "Di"
        case .wednesday: return "Mi"
        case .thursday: return "Do"
        case .friday: return "Fr"
        case .saturday: return "Sa"
        case .sunday: return "So"
        }
    }

    var fullName: String {
        switch self {
        case .monday: return "Montag"
        case .tuesday: return "Dienstag"
        case .wednesday: return "Mittwoch"
        case .thursday: return "Donnerstag"
        case .friday: return "Freitag"
        case .saturday: return "Samstag"
        case .sunday: return "Sonntag"
        }
    }

    static var orderedMondayFirst: [Weekday] {
        [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]
    }
}

/// Latest wake-up time configured for a specific weekday.
struct WeekdayDeadline: Codable, Equatable {
    var hour: Int
    var minute: Int
    var isEnabled: Bool

    var formattedTime: String {
        String(format: "%02d:%02d", hour, minute)
    }

    static let defaultWorkday = WeekdayDeadline(hour: 7, minute: 30, isEnabled: true)
    static let defaultWeekend = WeekdayDeadline(hour: 9, minute: 30, isEnabled: true)
}

/// Selectable alarm sound for AlarmKit.
enum AlarmTone: String, CaseIterable, Codable, Identifiable {
    case systemDefault = "system"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .systemDefault: return "System-Standard"
        }
    }

    var fileName: String? {
        nil
    }
}

enum ActiveAlarmMode: String, Codable, Equatable {
    case sleep = "Schlaf"
    case powerNap = "Power-Nap"

    var badgeTitle: String {
        switch self {
        case .sleep: return "SCHLAF-WECKER AKTIV"
        case .powerNap: return "POWER-NAP AKTIV"
        }
    }

    var shortLabel: String {
        switch self {
        case .sleep: return "Schlaf"
        case .powerNap: return "Power-Nap"
        }
    }

    var systemImage: String {
        switch self {
        case .sleep: return "moon.zzz.fill"
        case .powerNap: return "bolt.fill"
        }
    }
}

/// Adaptive sleep parameters shared between the App and the Widget via App Groups.
struct SleepParameters: Codable, Equatable {
    /// Estimated time to fall asleep in minutes.
    var onsetLatencyMinutes: Double = 10.0
    /// Personal sleep cycle duration in minutes.
    var cycleLengthMinutes: Double = 90.0
    /// Maximum minutes before a cycle's end where waking at the deadline is preferred over dropping a full cycle.
    var toleranceMinutes: Double = 20.0
    /// Selected alarm tone.
    var alarmTone: AlarmTone = .systemDefault
    /// Optional imported custom audio file stored in Library/Sounds.
    var customSoundFileName: String? = nil
    var customSoundDisplayName: String? = nil

    var activeSoundLabel: String {
        customSoundDisplayName ?? alarmTone.displayName
    }

    enum CodingKeys: String, CodingKey {
        case onsetLatencyMinutes, cycleLengthMinutes, toleranceMinutes, alarmTone, customSoundFileName, customSoundDisplayName
    }

    init(
        onsetLatencyMinutes: Double = 10.0,
        cycleLengthMinutes: Double = 90.0,
        toleranceMinutes: Double = 20.0,
        alarmTone: AlarmTone = .systemDefault,
        customSoundFileName: String? = nil,
        customSoundDisplayName: String? = nil
    ) {
        self.onsetLatencyMinutes = onsetLatencyMinutes
        self.cycleLengthMinutes = cycleLengthMinutes
        self.toleranceMinutes = toleranceMinutes
        self.alarmTone = alarmTone
        self.customSoundFileName = customSoundFileName
        self.customSoundDisplayName = customSoundDisplayName
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        onsetLatencyMinutes = try c.decodeIfPresent(Double.self, forKey: .onsetLatencyMinutes) ?? 10.0
        cycleLengthMinutes = try c.decodeIfPresent(Double.self, forKey: .cycleLengthMinutes) ?? 90.0
        toleranceMinutes = try c.decodeIfPresent(Double.self, forKey: .toleranceMinutes) ?? 20.0
        alarmTone = try c.decodeIfPresent(AlarmTone.self, forKey: .alarmTone) ?? .systemDefault
        customSoundFileName = try c.decodeIfPresent(String.self, forKey: .customSoundFileName)
        customSoundDisplayName = try c.decodeIfPresent(String.self, forKey: .customSoundDisplayName)
    }

    mutating func clamp() {
        onsetLatencyMinutes = min(max(onsetLatencyMinutes, 3), 30)
        cycleLengthMinutes = min(max(cycleLengthMinutes, 75), 110)
        toleranceMinutes = min(max(toleranceMinutes, 0), 35)
    }
}

/// Natural, non-technical morning feeling used to silently tune sleep parameters.
enum MorningMood: Int, Codable, CaseIterable, Identifiable {
    case groggy = 1
    case tired = 2
    case good = 4
    case refreshed = 5

    var id: Int { rawValue }

    var emoji: String {
        switch self {
        case .groggy: return "😴"
        case .tired: return "🥱"
        case .good: return "🙂"
        case .refreshed: return "⚡️"
        }
    }

    var label: String {
        switch self {
        case .groggy: return "Zerschlagen"
        case .tired: return "Etwas müde"
        case .good: return "Gut"
        case .refreshed: return "Topfit"
        }
    }
}

/// Stores a planned sleep session so the user can rate it the next morning and view long-term trends.
struct SleepSession: Codable, Identifiable, Equatable {
    let id: UUID
    let bedtime: Date
    let estimatedSleepStart: Date
    let plannedWakeTime: Date
    let deadline: Date
    let completedCycles: Int
    let usedToleranceWindow: Bool
    var morningRating: Int?
    var isFeedbackDismissed: Bool = false

    var sleepDurationHours: Double {
        max(0, plannedWakeTime.timeIntervalSince(estimatedSleepStart) / 3600.0)
    }

    enum CodingKeys: String, CodingKey {
        case id, bedtime, estimatedSleepStart, plannedWakeTime, deadline, completedCycles, usedToleranceWindow, morningRating, isFeedbackDismissed
    }

    init(
        id: UUID,
        bedtime: Date,
        estimatedSleepStart: Date,
        plannedWakeTime: Date,
        deadline: Date,
        completedCycles: Int,
        usedToleranceWindow: Bool,
        morningRating: Int? = nil,
        isFeedbackDismissed: Bool = false
    ) {
        self.id = id
        self.bedtime = bedtime
        self.estimatedSleepStart = estimatedSleepStart
        self.plannedWakeTime = plannedWakeTime
        self.deadline = deadline
        self.completedCycles = completedCycles
        self.usedToleranceWindow = usedToleranceWindow
        self.morningRating = morningRating
        self.isFeedbackDismissed = isFeedbackDismissed
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        bedtime = try c.decode(Date.self, forKey: .bedtime)
        estimatedSleepStart = try c.decode(Date.self, forKey: .estimatedSleepStart)
        plannedWakeTime = try c.decode(Date.self, forKey: .plannedWakeTime)
        deadline = try c.decode(Date.self, forKey: .deadline)
        completedCycles = try c.decode(Int.self, forKey: .completedCycles)
        usedToleranceWindow = try c.decode(Bool.self, forKey: .usedToleranceWindow)
        morningRating = try c.decodeIfPresent(Int.self, forKey: .morningRating)
        isFeedbackDismissed = try c.decodeIfPresent(Bool.self, forKey: .isFeedbackDismissed) ?? false
    }
}
