import EventKit
import Foundation

@MainActor
enum ReminderWrite {
    /// Plan a new Apple reminder. Nothing is saved until the user approves.
    static func plan(args: [String: Any]) async -> PendingAction {
        let title = str(args, ["title", "name", "text", "reminder"]).trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty {
            return .failed(kind: .reminder, summary: "The reminder needs a title.")
        }
        let dueRaw = str(args, ["due", "due_date", "when", "date", "deadline"])
        var due: Date? = nil
        var allDay = true
        if !dueRaw.isEmpty {
            guard let parsed = parseDue(dueRaw) else {
                return .failed(kind: .reminder, summary: "I couldn't read that due date. Try 2026-11-20, or 2026-11-20T15:00, or today / tomorrow.")
            }
            due = parsed.date
            allDay = parsed.allDay
        }
        let listName = str(args, ["list", "list_name", "calendar", "in"]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard await CalendarTools.ensureReminders() else {
            return .failed(kind: .reminder, summary: CalendarTools.denialReminders)
        }
        let existing = reminderLists()
        let chosen: EKCalendar?
        var willCreate = false
        if listName.isEmpty {
            chosen = defaultList() ?? existing.first
            if chosen == nil {
                return .failed(kind: .reminder, summary: "There's no Reminders list I can add to.")
            }
        } else if let found = existing.first(where: { $0.title.compare(listName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
            chosen = found
        } else {
            chosen = nil
            willCreate = true
        }
        var summary = "Add reminder “\(title)”"
        if let due {
            let when = due.formatted(date: .complete, time: allDay ? .omitted : .shortened)
            summary += allDay ? " due \(when)" : " due \(when)"
        }
        let listLabel = chosen?.title ?? listName
        summary += " to the “\(listLabel)” list."
        if willCreate {
            summary += " This will also create a new Reminders list named “\(listName)”."
        }
        summary += "\nNothing is saved until you approve."
        var a = PendingAction(
            id: UUID(),
            kind: .reminder,
            title: "Add reminder",
            summary: summary,
            transfers: [],
            warnings: [],
            phase: .pending,
            resultText: nil,
            undoID: nil,
            ensureFolder: nil
        )
        a.eventTitle = title
        a.eventStart = due
        a.eventAllDay = allDay
        a.reminderList = chosen?.title ?? listName
        a.reminderCreateList = willCreate
        return a
    }

    static func save(_ action: PendingAction) -> PendingAction {
        var action = action
        guard let title = action.eventTitle, !title.isEmpty else {
            action.phase = .failed; action.resultText = "That reminder is missing a title."; return action
        }
        let status = EKEventStore.authorizationStatus(for: .reminder)
        guard status == .fullAccess || status == .writeOnly else {
            action.phase = .failed; action.resultText = CalendarTools.denialReminders; return action
        }
        let store = CalendarTools.store
        let listName = action.reminderList?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var createdList: EKCalendar? = nil
        let calendar: EKCalendar
        if let existing = reminderLists().first(where: { $0.title.compare(listName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
            calendar = existing
        } else if action.reminderCreateList, !listName.isEmpty {
            let cal = EKCalendar(for: .reminder, eventStore: store)
            cal.title = listName
            if let src = store.sources.first(where: { $0.sourceType == .local }) ?? store.sources.first(where: { $0.sourceType == .calDAV }) ?? store.defaultCalendarForNewReminders()?.source ?? store.sources.first {
                cal.source = src
            } else {
                action.phase = .failed; action.resultText = "There's no Reminders account I can add a list to."; return action
            }
            do { try store.saveCalendar(cal, commit: true) } catch {
                action.phase = .failed; action.resultText = "Couldn't create the list “\(listName)”: \(error.localizedDescription)"; return action
            }
            createdList = cal
            calendar = cal
        } else if let fallback = defaultList() ?? reminderLists().first {
            calendar = fallback
        } else {
            action.phase = .failed; action.resultText = "There's no Reminders list I can add to."; return action
        }
        let rem = EKReminder(eventStore: store)
        rem.calendar = calendar
        rem.title = title
        if let due = action.eventStart {
            var parts: Set<Calendar.Component> = [.year, .month, .day]
            if !action.eventAllDay { parts.formUnion([.hour, .minute]) }
            rem.dueDateComponents = Calendar.current.dateComponents(parts, from: due)
            if !action.eventAllDay {
                rem.addAlarm(EKAlarm(absoluteDate: due))
            }
        }
        do { try store.save(rem, commit: true) } catch {
            if let createdList { try? store.removeCalendar(createdList, commit: true) }
            action.phase = .failed; action.resultText = "Couldn't add the reminder: \(error.localizedDescription)"; return action
        }
        let steps = [UndoStep(op: "deleteReminder", from: nil, to: createdList?.calendarIdentifier, path: rem.calendarItemIdentifier)]
        guard let id = UndoLog.record(kind: "reminder", summary: "Add reminder “\(title)”", steps: steps) else {
            try? store.remove(rem, commit: true)
            if let createdList { try? store.removeCalendar(createdList, commit: true) }
            action.phase = .failed; action.resultText = "Could not save the undo log, so I did not keep the reminder."; return action
        }
        action.phase = .done
        action.undoID = id
        let when: String
        if let due = action.eventStart {
            when = ", due " + due.formatted(date: .complete, time: action.eventAllDay ? .omitted : .shortened)
        } else {
            when = ""
        }
        action.resultText = "DONE: added “\(title)” to the “\(calendar.title)” list\(when). Tell the user it is done. They have an Open in chat button and an Open in Reminders button. They can say \"undo\" to remove this reminder."
        return action
    }

    /// Undo helper: delete the reminder we added, and a list we created if it is now empty.
    static func undo(identifier: String, createdListId: String?) -> String? {
        let store = CalendarTools.store
        if let rem = store.calendarItem(withIdentifier: identifier) as? EKReminder {
            do { try store.remove(rem, commit: true) } catch {
                return "Couldn't remove the reminder: \(error.localizedDescription)"
            }
        }
        if let listId = createdListId, let cal = store.calendar(withIdentifier: listId) {
            do { try store.removeCalendar(cal, commit: true) } catch {
                // Leave the list if it still has reminders or the account will not allow it.
            }
        }
        return nil
    }

    private static func reminderLists() -> [EKCalendar] {
        CalendarTools.store.calendars(for: .reminder).filter(\.allowsContentModifications)
    }

    private static func defaultList() -> EKCalendar? {
        if let d = CalendarTools.store.defaultCalendarForNewReminders(), d.allowsContentModifications { return d }
        return reminderLists().first
    }

    private static func parseDue(_ raw: String) -> CalendarWhen.Parsed? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // Date-only values are local all-day, not UTC midnight (which is the previous evening here).
        if text.count == 10 {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = .current
            f.dateFormat = "yyyy-MM-dd"
            if let date = f.date(from: text) {
                return CalendarWhen.Parsed(date: Calendar.current.startOfDay(for: date), allDay: true)
            }
        }
        if let parsed = CalendarWhen.parse(text) { return parsed }
        let lower = text.lowercased()
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        if lower == "today" { return CalendarWhen.Parsed(date: today, allDay: true) }
        if lower == "tomorrow", let d = cal.date(byAdding: .day, value: 1, to: today) {
            return CalendarWhen.Parsed(date: d, allDay: true)
        }
        return nil
    }

    private static func str(_ args: [String: Any], _ keys: [String]) -> String {
        for k in keys {
            if let s = args[k] as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return s }
        }
        return ""
    }
}
