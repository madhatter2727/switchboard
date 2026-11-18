import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// Nov 18: start or stop Typd (the local dictation app) the same way its
/// hotkey does — a tap of Right Command, unless the user has set another key
/// in Typd's settings. The Notes record button and the chat mic use this so
/// words land in the focused text field. Talk mode does not.
enum TypdCtl {
    static let bundleId = "ai.typd.app"
    static let appPath = "/Applications/Typd.app"
    private static let settingsPath = NSHomeDirectory() + "/Library/Application Support/typd/settings.json"

    static func handle(_ d: [String: Any]) -> [String: Any] {
        let want = (d["want"] as? String ?? "toggle").lowercased()
        let dry = d["dry"] as? Bool == true || (d["dry"] as? NSNumber)?.boolValue == true
        let installed = FileManager.default.fileExists(atPath: appPath)
        var running = isRunning()
        let hotkey = currentHotkey()
        var out: [String: Any] = [
            "ok": true,
            "installed": installed,
            "running": running,
            "hotkey": hotkey.label,
            "want": want,
            "axTrusted": AXIsProcessTrusted()
        ]
        if !installed {
            out["ok"] = false
            out["error"] = "Typd is not in the Applications folder. Install Typd, then try again."
            return out
        }
        if dry { return out }
        if !running {
            launchInBackground()
            let until = Date().addingTimeInterval(6)
            while Date() < until && !isRunning() { Thread.sleep(forTimeInterval: 0.15) }
            running = isRunning()
            out["running"] = running
            if !running {
                out["ok"] = false
                out["error"] = "Typd would not start. Open Typd once yourself, then try again."
                return out
            }
            Thread.sleep(forTimeInterval: 0.4)
        }
        // If we already know Typd is in the state the caller wants, do not tap the key again.
        if want == "start" || want == "stop" {
            let on = looksListening()
            out["listeningBefore"] = on
            if want == "start" && on { out["posted"] = false; out["listening"] = true; return out }
            if want == "stop" && !on { out["posted"] = false; out["listening"] = false; return out }
        }
        if !AXIsProcessTrusted() {
            // One prompt is enough; the click will work after Switchboard is allowed.
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
            out["axTrusted"] = AXIsProcessTrusted()
            if !AXIsProcessTrusted() {
                out["ok"] = false
                out["error"] = "Switchboard needs to be allowed under System Settings > Privacy & Security > Accessibility so it can press Typd's key for you. Turn that on, then try again."
                return out
            }
        }
        let posted = postHotkey(hotkey)
        out["posted"] = posted
        if !posted {
            out["ok"] = false
            out["error"] = "Could not press Typd's key (\(hotkey.label))."
            return out
        }
        Thread.sleep(forTimeInterval: 0.35)
        let on = looksListening()
        out["listening"] = on
        if want == "start" && !on {
            // First launch can miss the first tap; try once more.
            _ = postHotkey(hotkey)
            Thread.sleep(forTimeInterval: 0.35)
            out["postedTwice"] = true
            out["listening"] = looksListening()
        }
        return out
    }

    static func isRunning() -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).isEmpty
    }

    /// Start Typd without bringing its window forward, so the focused Switchboard field stays focused.
    static func launchInBackground() {
        let url = URL(fileURLWithPath: appPath)
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: cfg) { _, _ in }
    }

    /// Best-effort: Typd's dictation HUD is a small floating bar. The home/settings window
    /// stays on screen while idle (about 860×580), and must not be treated as "listening".
    static func looksListening() -> Bool {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        for w in list where (w[kCGWindowOwnerName as String] as? String) == "Typd" {
            let bounds = w[kCGWindowBounds as String] as? [String: Any]
            let h = (bounds?["Height"] as? NSNumber)?.doubleValue ?? 0
            let wdt = (bounds?["Width"] as? NSNumber)?.doubleValue ?? 0
            let layer = (w[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            // HUD / overlay only: short and not the wide settings window.
            if layer > 0 && h > 16 && h < 280 { return true }
            if wdt > 40 && wdt < 700 && h > 16 && h < 220 { return true }
        }
        return false
    }

    struct Hotkey {
        var label: String
        var key: CGKeyCode
        var flags: CGEventFlags
    }

    static func currentHotkey() -> Hotkey {
        var raw = "RightMeta"
        if let data = FileManager.default.contents(atPath: settingsPath),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let h = obj["hotkey"] as? String, !h.isEmpty {
            raw = h
        }
        return parseHotkey(raw)
    }

    /// Typd stores bindings like "RightMeta", "LeftMeta", "Ctrl+Space", "Alt+Shift+Space".
    static func parseHotkey(_ raw: String) -> Hotkey {
        let parts = raw.split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        var flags: CGEventFlags = []
        var key: CGKeyCode = 0x36 // Right Command
        var sawKey = false
        for p in parts {
            let u = p.lowercased()
            switch u {
            case "rightmeta", "rightcommand", "right cmd", "right cmd.":
                flags.insert(.maskCommand); key = 0x36; sawKey = true
            case "leftmeta", "leftcommand", "meta", "command", "cmd":
                flags.insert(.maskCommand); key = 0x37; sawKey = true
            case "ctrl", "control", "leftcontrol", "rightcontrol":
                flags.insert(.maskControl)
            case "alt", "option", "leftalt", "rightalt", "leftoption", "rightoption":
                flags.insert(.maskAlternate)
            case "shift", "leftshift", "rightshift":
                flags.insert(.maskShift)
            case "fn", "function":
                flags.insert(.maskSecondaryFn)
            case "space":
                key = 0x31; sawKey = true
            case "return", "enter":
                key = 0x24; sawKey = true
            case "escape", "esc":
                key = 0x35; sawKey = true
            case "tab":
                key = 0x30; sawKey = true
            default:
                if p.count == 1, let ch = p.uppercased().unicodeScalars.first {
                    // ANSI letter keys: A = 0x00, etc. Use a small map for letters and digits.
                    if let k = letterKey[Character(ch)] { key = k; sawKey = true }
                }
            }
        }
        // A lone modifier (Right Command) is itself the key; flags go with the key-down.
        if !sawKey && parts.isEmpty { flags.insert(.maskCommand); key = 0x36 }
        if key == 0x36 || key == 0x37 { flags.insert(.maskCommand) }
        return Hotkey(label: raw, key: key, flags: flags)
    }

    static func postHotkey(_ hk: Hotkey) -> Bool {
        guard let src = CGEventSource(stateID: .hidSystemState) else { return false }
        guard let down = CGEvent(keyboardEventSource: src, virtualKey: hk.key, keyDown: true) else { return false }
        guard let up = CGEvent(keyboardEventSource: src, virtualKey: hk.key, keyDown: false) else { return false }
        down.flags = hk.flags
        up.flags = []
        down.post(tap: .cghidEventTap)
        // A short hold so Typd's tap (which distinguishes a tap from a chord) sees a clean press.
        usleep(40_000)
        up.post(tap: .cghidEventTap)
        return true
    }

    /// Letter/digit virtual key codes (US ANSI). Enough for a custom Typd hotkey.
    private static let letterKey: [Character: CGKeyCode] = [
        "A": 0x00, "S": 0x01, "D": 0x02, "F": 0x03, "H": 0x04, "G": 0x05, "Z": 0x06, "X": 0x07,
        "C": 0x08, "V": 0x09, "B": 0x0B, "Q": 0x0C, "W": 0x0D, "E": 0x0E, "R": 0x0F, "Y": 0x10,
        "T": 0x11, "1": 0x12, "2": 0x13, "3": 0x14, "4": 0x15, "6": 0x16, "5": 0x17, "9": 0x19,
        "7": 0x1A, "8": 0x1C, "0": 0x1D, "O": 0x1F, "U": 0x20, "I": 0x22, "P": 0x23, "L": 0x25,
        "J": 0x26, "K": 0x28, "N": 0x2D, "M": 0x2E
    ]
}

/// Read or save a file already inside the home folder, for the Open in chat card.
enum LocalText {
    static let cap = 200_000
    static let textExts: Set<String> = [
        "txt", "md", "markdown", "csv", "tsv", "json", "html", "htm", "css", "js", "ts", "py",
        "swift", "rb", "sh", "zsh", "xml", "yml", "yaml", "toml", "ini", "log", "rtf", "text"
    ]

    static func read(_ raw: String) -> [String: Any] {
        guard case .success(let path) = PathGuard.accept(raw) else {
            return ["ok": false, "error": "That file is outside the folders Switchboard is allowed to open."]
        }
        guard FileManager.default.fileExists(atPath: path) else {
            return ["ok": false, "error": "There is no file at \(AgentTools.short(path))."]
        }
        let ext = (path as NSString).pathExtension.lowercased()
        if ext == "key" || ext == "numbers" {
            let r = IWorkRead.read(path: path)
            if !r.ok {
                return ["ok": false, "path": path, "error": r.error ?? "Could not read that file.", "editable": false]
            }
            var out: [String: Any] = [
                "ok": true,
                "path": path,
                "text": r.text,
                "kind": r.kind,
                "truncated": false,
                "editable": false,
                "ext": ext,
                "short": AgentTools.short(path)
            ]
            if let rows = r.rows { out["rows"] = rows }
            return out
        }
        if ext == "pptx" || ext == "ppt" {
            switch SlideDeck.read(path: path) {
            case .failure(let err):
                return ["ok": false, "path": path, "error": err, "editable": false]
            case .success(let text):
                return [
                    "ok": true,
                    "path": path,
                    "text": text,
                    "kind": "slides",
                    "truncated": false,
                    "editable": false,
                    "ext": ext,
                    "short": AgentTools.short(path)
                ]
            }
        }
        if ext == "xlsx" || ext == "csv" || ext == "tsv" {
            switch Spreadsheet.read(path: path) {
            case .failure(let err):
                return ["ok": false, "path": path, "error": err, "editable": false]
            case .success(let grid):
                return [
                    "ok": true,
                    "path": path,
                    "text": Spreadsheet.text(from: grid),
                    "rows": grid,
                    "kind": "sheet",
                    "truncated": false,
                    "editable": ext == "csv" || ext == "tsv",
                    "ext": ext,
                    "short": AgentTools.short(path)
                ]
            }
        }
        let (ok, text) = mainSync { FileTools2.extractFullText(path: path) }
        var body = ok ? text : (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        if body.isEmpty && !ok {
            return ["ok": false, "path": path, "error": "This file can't be shown as text. Use Open in Finder.", "editable": false]
        }
        var truncated = false
        if body.count > cap {
            body = String(body.prefix(cap))
            truncated = true
        }
        return [
            "ok": true,
            "path": path,
            "text": body,
            "truncated": truncated,
            "editable": textExts.contains(ext),
            "ext": ext,
            "short": AgentTools.short(path)
        ]
    }

    static func write(path raw: String, text: String) -> [String: Any] {
        guard case .success(let path) = PathGuard.accept(raw) else {
            return ["ok": false, "error": "That file is outside the folders Switchboard is allowed to change."]
        }
        let ext = (path as NSString).pathExtension.lowercased()
        guard textExts.contains(ext) else {
            return ["ok": false, "error": "Switchboard can only save text files from this card. Use Open in Finder for this one."]
        }
        guard FileManager.default.fileExists(atPath: path) else {
            return ["ok": false, "error": "There is no file at \(AgentTools.short(path))."]
        }
        do {
            try text.write(toFile: path, atomically: true, encoding: .utf8)
            return ["ok": true, "path": path, "short": AgentTools.short(path)]
        } catch {
            return ["ok": false, "error": "Could not save: \(error.localizedDescription)"]
        }
    }
}
