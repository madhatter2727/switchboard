import AppKit
import Foundation
import PDFKit

/// Reads Keynote (.key) and Numbers (.numbers) files. The packages are zip/IWA, which
/// we cannot parse without a library, so this asks Keynote or Numbers to export a
/// temporary .pptx or .xlsx in a scratch folder, reads that, then moves it to the Trash.
enum IWorkRead {
    struct Outcome {
        var ok: Bool
        var text: String
        var kind: String
        var rows: [[String]]? = nil
        var error: String? = nil
    }

    static func read(path: String) -> Outcome {
        let ext = (path as NSString).pathExtension.lowercased()
        if ext == "key" { return readKey(path) }
        if ext == "numbers" { return readNumbers(path) }
        return Outcome(ok: false, text: "", kind: "file", error: "This is not a Keynote or Numbers file.")
    }

    /// If a .key is missing, mention a same-name .pptx but never treat that as the file we were asked to read.
    static func missingPathMessage(_ path: String) -> String {
        let short = AgentTools.short(path)
        var msg = "There is no file at \(short)."
        let ext = (path as NSString).pathExtension.lowercased()
        if ext == "key" {
            let pptx = ((path as NSString).deletingPathExtension) + ".pptx"
            if FileManager.default.fileExists(atPath: pptx) {
                msg += " There is a PowerPoint file at \(AgentTools.short(pptx)). I did not open that instead. If you want that file, ask me to read the .pptx."
            }
        }
        return msg
    }

    /// Test helper: write a tiny Keynote or Numbers file at path. Not a model tool.
    static func writeScratch(kind: String, path: String) -> [String: Any] {
        let ext = kind == "numbers" ? "numbers" : "key"
        var dest = path
        if (dest as NSString).pathExtension.lowercased() != ext {
            dest = ((dest as NSString).deletingPathExtension) + ".\(ext)"
        }
        let parent = (dest as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
        if ext == "key" {
            let src = """
            with timeout of 60 seconds
            tell application "Keynote"
              set d to make new document
              tell the first slide of d
                set the object text of the default title item to "Scratch Keynote"
                set the object text of the default body item to "Milk" & return & "Eggs" & return & "Bread"
              end tell
              save d in POSIX file \(FileWrite.asText(dest))
              close d saving no
            end tell
            end timeout
            """
            let launched = !isRunning("com.apple.iWork.Keynote")
            if let err = run(src, app: "Keynote", bundle: "com.apple.iWork.Keynote") {
                if launched { quitIfIdle("Keynote", bundle: "com.apple.iWork.Keynote") }
                return ["ok": false, "error": err]
            }
            if launched { quitIfIdle("Keynote", bundle: "com.apple.iWork.Keynote") }
            return ["ok": true, "path": dest]
        } else {
            let src = """
            with timeout of 60 seconds
            tell application "Numbers"
              set d to make new document
              tell table 1 of sheet 1 of d
                set value of cell "A1" to "Item"
                set value of cell "B1" to "Amount"
                set value of cell "A2" to "Rent"
                set value of cell "B2" to 1200
                set value of cell "A3" to "Food"
                set value of cell "B3" to 400
              end tell
              save d in POSIX file \(FileWrite.asText(dest))
              close d saving no
            end tell
            end timeout
            """
            let launched = !isRunning("com.apple.iWork.Numbers")
            if let err = run(src, app: "Numbers", bundle: "com.apple.iWork.Numbers") {
                if launched { quitIfIdle("Numbers", bundle: "com.apple.iWork.Numbers") }
                return ["ok": false, "error": err]
            }
            if launched { quitIfIdle("Numbers", bundle: "com.apple.iWork.Numbers") }
            return ["ok": true, "path": dest]
        }
    }

    static func permission(bundle: String) -> String {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundle)
        let st = AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, false)
        switch Int(st) {
        case 0: return "allowed"
        case -1743: return "denied"
        case -1744: return "notAskedYet"
        case -600: return "notRunning"
        default: return "status \(st)"
        }
    }

    // MARK: - readers

    private static func readKey(_ path: String) -> Outcome {
        let dest = scratchPath(ext: "pptx")
        let launched = !isRunning("com.apple.iWork.Keynote")
        let script = exportScript(app: "Keynote", src: path, dest: dest, format: "Microsoft PowerPoint")
        if let err = run(script, app: "Keynote", bundle: "com.apple.iWork.Keynote") {
            if launched { quitIfIdle("Keynote", bundle: "com.apple.iWork.Keynote") }
            if let fallback = previewPDF(path) {
                return Outcome(ok: true, text: fallback + "\n\n(This is the preview saved in the file. For the full slide text, allow Switchboard to control Keynote in System Settings > Privacy & Security > Automation.)", kind: "slides")
            }
            return Outcome(ok: false, text: "", kind: "slides", error: err)
        }
        let parsed = SlideDeck.read(path: dest)
        trash(dest)
        if launched { quitIfIdle("Keynote", bundle: "com.apple.iWork.Keynote") }
        switch parsed {
        case .failure(let m): return Outcome(ok: false, text: "", kind: "slides", error: m)
        case .success(let text): return Outcome(ok: true, text: text, kind: "slides")
        }
    }

    private static func readNumbers(_ path: String) -> Outcome {
        let dest = scratchPath(ext: "xlsx")
        let launched = !isRunning("com.apple.iWork.Numbers")
        let script = exportScript(app: "Numbers", src: path, dest: dest, format: "Microsoft Excel")
        if let err = run(script, app: "Numbers", bundle: "com.apple.iWork.Numbers") {
            if launched { quitIfIdle("Numbers", bundle: "com.apple.iWork.Numbers") }
            if let fallback = previewPDF(path) {
                return Outcome(ok: true, text: fallback + "\n\n(This is the preview saved in the file. For the full spreadsheet, allow Switchboard to control Numbers in System Settings > Privacy & Security > Automation.)", kind: "sheet")
            }
            return Outcome(ok: false, text: "", kind: "sheet", error: err)
        }
        let parsed = Spreadsheet.read(path: dest)
        var rows: [[String]]? = nil
        var text: String
        switch parsed {
        case .failure(let m):
            trash(dest)
            if launched { quitIfIdle("Numbers", bundle: "com.apple.iWork.Numbers") }
            return Outcome(ok: false, text: "", kind: "sheet", error: m)
        case .success(let grid):
            rows = grid
            text = Spreadsheet.text(from: grid)
        }
        trash(dest)
        if launched { quitIfIdle("Numbers", bundle: "com.apple.iWork.Numbers") }
        return Outcome(ok: true, text: text, kind: "sheet", rows: rows)
    }

    private static func exportScript(app: String, src: String, dest: String, format: String) -> String {
        // Open only if it is not already open; never close a document the user already had open.
        """
        with timeout of 60 seconds
        tell application "\(app)"
          set srcPath to \(FileWrite.asText(src))
          set destPath to \(FileWrite.asText(dest))
          set alreadyOpen to false
          set theDoc to missing value
          repeat with d in documents
            try
              if POSIX path of (file of d) is srcPath then
                set alreadyOpen to true
                set theDoc to d
              end if
            end try
          end repeat
          if alreadyOpen is false then set theDoc to open POSIX file srcPath
          export theDoc to POSIX file destPath as \(format)
          if alreadyOpen is false then close theDoc saving no
        end tell
        end timeout
        """
    }

    private static func run(_ source: String, app: String, bundle: String) -> String? {
        let perm = permission(bundle: bundle)
        if perm == "denied" {
            return "PERMISSION_DENIED: macOS has not allowed Switchboard to control \(app) yet. Tell the user: open System Settings > Privacy & Security > Automation, find Switchboard, and turn on \(app). Then ask again."
        }
        var err: NSDictionary?
        var result: NSAppleEventDescriptor?
        let done = DispatchSemaphore(value: 0)
        FileWrite.scriptQueue.async {
            result = NSAppleScript(source: source)?.executeAndReturnError(&err)
            done.signal()
        }
        if done.wait(timeout: .now() + 45) == .timedOut {
            return "\(app) took too long to respond. If it is showing a Welcome or template window, open \(app) once yourself, click through that screen, then ask again."
        }
        _ = result
        if let e = err {
            let n = (e[NSAppleScript.errorNumber] as? Int) ?? 0
            let msg = (e[NSAppleScript.errorMessage] as? String) ?? "unknown"
            if n == -1743 || n == -1744 {
                return "PERMISSION_DENIED: macOS has not allowed Switchboard to control \(app) yet. Tell the user: open System Settings > Privacy & Security > Automation, find Switchboard, and turn on \(app). Then ask again."
            }
            if n == -1712, permission(bundle: bundle) != "allowed" {
                return "PERMISSION_PENDING: macOS is showing a box that says “Switchboard wants access to control \(app)”. Tell the user plainly: click Allow on that box, then ask again."
            }
            return "\(app) could not export that file (error \(n): \(msg))."
        }
        return nil
    }

    private static func previewPDF(_ path: String) -> String? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return nil }
        let candidates = ["QuickLook/Preview.pdf", "preview.pdf", "Preview.pdf", "QuickLook/Thumbnail.pdf"]
        guard let pdfData = ZipStore.unpackData(data, names: candidates) else { return nil }
        guard let doc = PDFDocument(data: pdfData) else { return nil }
        let text = (doc.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private static func scratchPath(ext: String) -> String {
        let dir = (NSHomeDirectory() as NSString).appendingPathComponent("Library/Application Support/Model Picker/read-scratch")
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        return (dir as NSString).appendingPathComponent("export-\(UUID().uuidString).\(ext)")
    }

    private static func trash(_ path: String) {
        guard FileManager.default.fileExists(atPath: path) else { return }
        let src = "tell application \"Finder\" to delete POSIX file \(FileWrite.asText(path))"
        var err: NSDictionary?
        FileWrite.scriptQueue.sync { _ = NSAppleScript(source: src)?.executeAndReturnError(&err) }
    }

    private static func isRunning(_ bundle: String) -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundle }
    }

    private static func quitIfIdle(_ app: String, bundle: String) {
        // Only quit if we launched it and it has no open documents left.
        let src = """
        tell application "\(app)"
          if (count of documents) is 0 then quit
        end tell
        """
        var err: NSDictionary?
        FileWrite.scriptQueue.sync { _ = NSAppleScript(source: src)?.executeAndReturnError(&err) }
    }
}

