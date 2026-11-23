import AppKit
import Foundation

/// Opens Reminders or Calendar from a created-item button. A bare
/// `x-apple-reminderkit://` URL often does nothing, so we activate the app
/// itself when a deep link is missing or does not come to the front.
enum AppLaunch {
    static func openReminders(identifier: String?) -> [String: Any] {
        var openedItem = false
        let id = identifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !id.isEmpty {
            let enc = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
            if let u = URL(string: "x-apple-reminderkit://REMCDReminder/\(enc)") {
                openedItem = NSWorkspace.shared.open(u)
            }
        }
        let app = activate(bundleId: "com.apple.reminders", paths: [
            "/System/Applications/Reminders.app",
            "/Applications/Reminders.app"
        ])
        if openedItem || app { return ["ok": true] }
        return ["ok": false, "error": "I couldn't open the Reminders app."]
    }

    static func openCalendar(identifier: String?) -> [String: Any] {
        var openedItem = false
        let id = identifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !id.isEmpty {
            let enc = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
            for raw in ["ical://ekevent/\(enc)", "x-apple-calevent://\(enc)"] {
                if let u = URL(string: raw), NSWorkspace.shared.open(u) {
                    openedItem = true
                    break
                }
            }
        }
        let app = activate(bundleId: "com.apple.iCal", paths: [
            "/System/Applications/Calendar.app",
            "/Applications/Calendar.app"
        ])
        if openedItem || app { return ["ok": true] }
        return ["ok": false, "error": "I couldn't open the Calendar app."]
    }

    private static func activate(bundleId: String, paths: [String]) -> Bool {
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first {
            return running.activate()
        }
        for path in paths where FileManager.default.fileExists(atPath: path) {
            if NSWorkspace.shared.open(URL(fileURLWithPath: path)) { return true }
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            return NSWorkspace.shared.open(url)
        }
        return false
    }
}
