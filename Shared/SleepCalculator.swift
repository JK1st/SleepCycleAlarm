import Foundation

struct SleepCalculationResult: Equatable {
    let bedtime: Date
    let estimatedSleepStart: Date
    let deadline: Date
    let wakeTime: Date
    let completedCycles: Int
    let totalSleepMinutes: Int
    let usedToleranceWindow: Bool

    var formattedWakeTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: wakeTime)
    }

    var formattedSleepDuration: String {
        let hours = totalSleepMinutes / 60
        let mins = totalSleepMinutes % 60
        return "\(hours)h \(String(format: "%02d", mins))m"
    }
}

enum SleepCalculator {
    /// Determines the next upcoming wake-up deadline date based on weekday settings.
    static func nextDeadline(
        from now: Date,
        deadlines: [Weekday: WeekdayDeadline],
        calendar: Calendar = .current
    ) -> Date {
        let todayDeadlineConfig = deadlineConfig(for: now, deadlines: deadlines, calendar: calendar)
        let todayCandidate = calendar.date(
            bySettingHour: todayDeadlineConfig.hour,
            minute: todayDeadlineConfig.minute,
            second: 0,
            of: now
        ) ?? now

        // If the deadline for today is still in the future (e.g., going to bed at 01:00 for 07:30), use today.
        if todayCandidate > now.addingTimeInterval(60 * 5) {
            return todayCandidate
        }

        // Otherwise target tomorrow morning's weekday deadline.
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        let tomorrowConfig = deadlineConfig(for: tomorrow, deadlines: deadlines, calendar: calendar)
        return calendar.date(
            bySettingHour: tomorrowConfig.hour,
            minute: tomorrowConfig.minute,
            second: 0,
            of: tomorrow
        ) ?? tomorrow
    }

    private static func deadlineConfig(
        for date: Date,
        deadlines: [Weekday: WeekdayDeadline],
        calendar: Calendar
    ) -> WeekdayDeadline {
        let weekdayInt = calendar.component(.weekday, from: date)
        let weekday = Weekday(rawValue: weekdayInt) ?? .monday
        return deadlines[weekday] ?? .defaultWorkday
    }

    /// Calculates the optimal wake-up time using sleep latency, cycle length, and light-sleep tolerance window.
    static func calculateOptimalWakeTime(
        bedtime: Date,
        deadline: Date,
        parameters: SleepParameters
    ) -> SleepCalculationResult {
        let sleepStart = bedtime.addingTimeInterval(parameters.onsetLatencyMinutes * 60)
        let availableMinutes = deadline.timeIntervalSince(sleepStart) / 60.0

        // Not enough time for a full cycle or already past deadline: wake at deadline.
        if availableMinutes <= parameters.cycleLengthMinutes {
            let safeWake = max(deadline, sleepStart.addingTimeInterval(15 * 60))
            let totalMins = max(0, Int(safeWake.timeIntervalSince(sleepStart) / 60))
            return SleepCalculationResult(
                bedtime: bedtime,
                estimatedSleepStart: sleepStart,
                deadline: deadline,
                wakeTime: safeWake,
                completedCycles: 0,
                totalSleepMinutes: totalMins,
                usedToleranceWindow: false
            )
        }

        let fullCycles = Int(floor(availableMinutes / parameters.cycleLengthMinutes))
        let nextCycleEnd = sleepStart.addingTimeInterval(Double(fullCycles + 1) * parameters.cycleLengthMinutes * 60)
        let overshootMinutes = nextCycleEnd.timeIntervalSince(deadline) / 60.0

        // If the deadline falls into the light-sleep / REM window at the end of the next cycle,
        // waking at the deadline avoids sacrificing nearly a full cycle of sleep.
        if overshootMinutes <= parameters.toleranceMinutes {
            let totalMins = Int(deadline.timeIntervalSince(sleepStart) / 60)
            return SleepCalculationResult(
                bedtime: bedtime,
                estimatedSleepStart: sleepStart,
                deadline: deadline,
                wakeTime: deadline,
                completedCycles: fullCycles + 1,
                totalSleepMinutes: totalMins,
                usedToleranceWindow: true
            )
        }

        let cycleWakeTime = sleepStart.addingTimeInterval(Double(fullCycles) * parameters.cycleLengthMinutes * 60)
        let totalMins = Int(cycleWakeTime.timeIntervalSince(sleepStart) / 60)
        return SleepCalculationResult(
            bedtime: bedtime,
            estimatedSleepStart: sleepStart,
            deadline: deadline,
            wakeTime: cycleWakeTime,
            completedCycles: fullCycles,
            totalSleepMinutes: totalMins,
            usedToleranceWindow: false
        )
    }

    /// Silently updates adaptive sleep parameters based on the user's natural morning mood.
    static func applyFeedback(
        to parameters: inout SleepParameters,
        session: SleepSession,
        mood: MorningMood
    ) {
        if session.usedToleranceWindow {
            switch mood {
            case .groggy:
                parameters.toleranceMinutes -= 4.0
                parameters.onsetLatencyMinutes -= 1.0
            case .tired:
                parameters.toleranceMinutes -= 2.0
            case .good:
                break
            case .refreshed:
                parameters.toleranceMinutes += 1.0
            }
        } else {
            switch mood {
            case .groggy:
                parameters.cycleLengthMinutes -= 2.0
                parameters.onsetLatencyMinutes -= 1.0
            case .tired:
                parameters.cycleLengthMinutes -= 1.0
            case .good:
                break
            case .refreshed:
                break
            }
        }

        parameters.clamp()
    }
}
