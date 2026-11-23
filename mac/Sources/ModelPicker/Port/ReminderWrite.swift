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
        let createRequested = flag(args, ["create_list", "createList", "make_list", "create_if_missing"], default: true)
        guard await CalendarTools.ensureReminders() else {
            return .failed(kind: .reminder, summary: CalendarTools.denialReminders)
        }
        let existing = reminderLists()
        let names = existing.map(\.title).filter { !$0.isEmpty }
        let namesNote = names.isEmpty ? "I can't see any Reminders lists I can add to." : "Your lists are: " + names.joined(separator: ", ") + "."
        let chosen: EKCalendar?
        var willCreate = false
        if listName.isEmpty {
            chosen = defaultList() ?? existing.first
            if chosen == nil {
                return .failed(kind: .reminder, summary: "There's no Reminders list I can add to. \(namesNote)")
            }
        } else if let found = existing.first(where: { $0.title.compare(listName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
            chosen = found
        } else if !createRequested {
            return .failed(kind: .reminder, summary: "There's no Reminders list named “\(listName)”. I did not add this reminder, and I did not create that list. \(namesNote) You can make the list in the Reminders app and ask again, or ask me to add it to an existing list.")
        } else if writableReminderSource() == nil {
            return .failed(kind: .reminder, summary: "There's no Reminders list named “\(listName)”, and I can't create a new list on this account. \(namesNote) I did not add this reminder.")
        } else {
            chosen = nil
            willCreate = true
        }
        var summary = "Add reminder “\(title)”"
        if let due {
            let when = due.formatted(date: .complete, time: allDay ? .omitted : .shortened)
            summary += " due \(when)"
        }
        let listLabel = chosen?.title ?? listName
        summary += " to the “\(listLabel)” list."
        if willCreate {
            summary += " That list does not exist yet, so this will also create a new Reminders list named “\(listName)” in the same account as your default list. If you do not want a new list, deny this and ask me to use a list you already have."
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
            action.phase = .failed; action.resultText = "That reminder is missing a title. Nothing was added."; return action
        }
        let status = EKEventStore.authorizationStatus(for: .reminder)
        guard status == .fullAccess || status == .writeOnly else {
            action.phase = .failed; action.resultText = CalendarTools.denialReminders; return action
        }
        let store = CalendarTools.store
        let listName = action.reminderList?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var createdList: EKCalendar? = nil
        let calendar: EKCalendar
        if listName.isEmpty, let fallback = defaultList() ?? reminderLists().first {
            calendar = fallback
        } else if let existing = reminderLists().first(where: { $0.title.compare(listName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
            calendar = existing
        } else if action.reminderCreateList, !listName.isEmpty {
            let cal = EKCalendar(for: .reminder, eventStore: store)
            cal.title = listName
            if let src = writableReminderSource() {
                cal.source = src
            } else {
                action.phase = .failed
                action.resultText = "Couldn't add the reminder: there's no Reminders account I can add a list to. Nothing was added."
                return action
            }
            do { try store.saveCalendar(cal, commit: true) } catch {
                action.phase = .failed
                action.resultText = "Couldn't create the list “\(listName)”: \(error.localizedDescription) Nothing was added."
                return action
            }
            createdList = cal
            calendar = cal
        } else if listName.isEmpty, let fallback = defaultList() ?? reminderLists().first {
            calendar = fallback
        } else {
            let names = reminderLists().map(\.title).filter { !$0.isEmpty }
            let namesNote = names.isEmpty ? "I can't see any Reminders lists I can add to." : "Your lists are: " + names.joined(separator: ", ") + "."
            action.phase = .failed
            action.resultText = "There's no Reminders list named “\(listName.isEmpty ? "that name" : listName)”, and I did not add this reminder to a different list. \(namesNote)"
            return action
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
            action.phase = .failed
            action.resultText = "Couldn't add the reminder: \(error.localizedDescription) Nothing was added."
            return action
        }
        let steps = [UndoStep(op: "deleteReminder", from: nil, to: createdList?.calendarIdentifier, path: rem.calendarItemIdentifier)]
        guard let id = UndoLog.record(kind: "reminder", summary: "Add reminder “\(title)”", steps: steps) else {
            try? store.remove(rem, commit: true)
            if let createdList { try? store.removeCalendar(createdList, commit: true) }
            action.phase = .failed
            action.resultText = "Could not save the undo log, so I did not keep the reminder. Nothing was added."
            return action
        }
        action.phase = .done
        action.undoID = id
        action.itemIdentifier = rem.calendarItemIdentifier
        let when: String
        if let due = action.eventStart {
            when = ", due " + due.formatted(date: .complete, time: action.eventAllDay ? .omitted : .shortened)
        } else {
            when = ""
        }
        action.resultText = "DONE: added “\(title)” to the “\(calendar.title)” list\(when). Tell the user it is done. They have Undo and Open in Reminders under the reply. They can say \"undo\" to remove this reminder."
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

    /// Prefer the same account as the default Reminders list (usually iCloud), not a hidden local source.
    private static func writableReminderSource() -> EKSource? {
        if let d = defaultList() { return d.source }
        let store = CalendarTools.store
        if let s = store.sources.first(where: { $0.sourceType == .calDAV }) { return s }
        if let s = store.sources.first(where: { $0.sourceType == .local }) { return s }
        return store.sources.first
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

    private static func flag(_ args: [String: Any], _ keys: [String], default def: Bool) -> Bool {
        for k in keys {
            if let b = args[k] as? Bool { return b }
            if let n = args[k] as? NSNumber { return n.boolValue }
            if let s = args[k] as? String {
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if ["true", "yes", "1"].contains(t) { return true }
                if ["false", "no", "0"].contains(t) { return false }
            }
        }
        return def
    }
}
