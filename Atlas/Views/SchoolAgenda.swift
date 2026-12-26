import Foundation

struct SchoolAgenda {
    struct Item: Identifiable {
        let id: String
        let date: Date
        let title: String
        let teacher: String
        let text: String
        let time: String?
        var isReminder: Bool { time != nil }
    }
    
    let days: [Date: [Item]]
    let dates: [Date]
    
    func remainingHomework(on date: Date, completed: Set<String>) -> Int {
        (days[date] ?? []).filter { !$0.isReminder && !completed.contains($0.id) }.count
    }

    init(entries: [RegistroEntry], reminders: [Promemoria], calendar: Calendar = .current) {
        var items: [Item] = []
        for entry in entries {
            var occurrences: [String: Int] = [:]
            for task in entry.compiti {
                guard let date = AtlasDate.parseSchoolDate(task.dataConsegna) else { continue }
                let key = "task-\(entry.pk)-\(task.dataConsegna)-\(task.compito)"
                let occurrence = occurrences[key, default: 0]
                occurrences[key] = occurrence + 1
                items.append(Item(id: "\(key)-\(occurrence)", date: date, title: entry.materia, teacher: entry.docente, text: task.compito, time: nil))
            }
        }
        for reminder in reminders {
            guard let date = AtlasDate.parseSchoolDateTime(day: reminder.datGiorno, time: reminder.oraInizio) else { continue }
            let time = [reminder.oraInizio, reminder.oraFine].filter { !$0.isEmpty }.joined(separator: " – ")
            items.append(Item(id: "event-\(reminder.pk)", date: date, title: "Promemoria", teacher: reminder.docente, text: reminder.desAnnotazioni, time: time))
        }
        items.sort { ($0.date, $0.title, $0.id) < ($1.date, $1.title, $1.id) }
        days = Dictionary(grouping: items) { calendar.startOfDay(for: $0.date) }
        dates = days.keys.sorted()
    }
}
