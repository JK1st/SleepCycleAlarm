import SwiftUI
import WidgetKit

struct WeekdayScheduleView: View {
    @EnvironmentObject var store: SleepStore

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Weekday.orderedMondayFirst) { day in
                        WeekdayRow(
                            day: day,
                            deadline: binding(for: day)
                        )
                    }
                } header: {
                    Text("Späteste Aufwachzeit pro Wochentag")
                } footer: {
                    Text("Der Wecker klingelt spätestens zu dieser Uhrzeit – oder am Ende des letzten vollen Schlafzyklus davor.")
                }
            }
            .navigationTitle("Wochentage")
        }
    }

    private func binding(for day: Weekday) -> Binding<WeekdayDeadline> {
        Binding(
            get: { store.deadlines[day] ?? .defaultWorkday },
            set: { newValue in
                store.deadlines[day] = newValue
                WidgetCenter.shared.reloadAllTimelines()
            }
        )
    }
}

private struct WeekdayRow: View {
    let day: Weekday
    @Binding var deadline: WeekdayDeadline

    private var dateBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: deadline.hour, minute: deadline.minute, second: 0, of: Date()) ?? Date()
            },
            set: { newDate in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                deadline.hour = comps.hour ?? 7
                deadline.minute = comps.minute ?? 30
            }
        )
    }

    var body: some View {
        HStack {
            Text(day.fullName)
                .font(.body.weight(.medium))
            Spacer()
            DatePicker("", selection: dateBinding, displayedComponents: .hourAndMinute)
                .labelsHidden()
        }
    }
}
