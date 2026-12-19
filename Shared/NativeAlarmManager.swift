import Foundation
import AlarmKit
import ActivityKit
import SwiftUI

struct SleepAlarmMetadata: AlarmMetadata {}

enum NativeAlarmError: LocalizedError {
    case permissionDenied

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Wecker-Berechtigung wurde verweigert. Bitte in den iPhone-Einstellungen aktivieren."
        }
    }
}

enum NativeAlarmManager {
    private static let manager = AlarmManager.shared

    static func ensureAuthorization() async throws {
        switch manager.authorizationState {
        case .authorized:
            return
        case .notDetermined:
            let state = try await manager.requestAuthorization()
            if state != .authorized {
                throw NativeAlarmError.permissionDenied
            }
        case .denied:
            throw NativeAlarmError.permissionDenied
        @unknown default:
            throw NativeAlarmError.permissionDenied
        }
    }

    static func scheduleAlarm(
        wakeTime: Date,
        title: String = "Schlafzyklus-Wecker",
        customSoundFileName: String?,
        existingAlarmID: UUID?
    ) async throws -> UUID {
        try await ensureAuthorization()

        if let existingAlarmID {
            try? manager.cancel(id: existingAlarmID)
        }

        let newID = UUID()
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: title))
        } else {
            let stopButton = AlarmButton(text: "Stopp", textColor: .white, systemImageName: "stop.fill")
            alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: title), stopButton: stopButton)
        }

        let presentation = AlarmPresentation(alert: alert)
        let attributes = AlarmAttributes<SleepAlarmMetadata>(
            presentation: presentation,
            metadata: SleepAlarmMetadata(),
            tintColor: .indigo
        )

        let sound: AlertConfiguration.AlertSound = if let customSoundFileName {
            .named(customSoundFileName)
        } else {
            .default
        }

        let configuration = AlarmManager.AlarmConfiguration.alarm(
            schedule: .fixed(wakeTime),
            attributes: attributes,
            sound: sound
        )

        _ = try await manager.schedule(id: newID, configuration: configuration)
        return newID
    }

    static func cancelAlarm(id: UUID) throws {
        try manager.cancel(id: id)
    }

    /// Returns true if the given alarm ID is still scheduled, counting down, or alerting in AlarmKit.
    static func isAlarmActive(id: UUID) -> Bool {
        guard manager.authorizationState == .authorized,
              let alarms = try? manager.alarms else { return false }
        return alarms.contains { $0.id == id }
    }
}
