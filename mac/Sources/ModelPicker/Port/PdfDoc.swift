import AppKit
import CoreText
import Foundation

/// Turns plain text or simple Markdown into a letter-size PDF.
enum PdfDoc {
    struct Doc {
        var title: String
        var body: String
        var preview: String
    }

    static func parse(args: [String: Any]) -> Result<Doc, String> {
        let title = Self.str(args, ["title", "heading", "subject", "name"]).trimmingCharacters(in: .whitespacesAndNewlines)
        var body = Self.str(args, ["text", "content", "body", "markdown", "md", "letter", "message"]).trimmingCharacters(in: .whitespacesAndNewlines)
        if body.isEmpty, let arr = args["items"] as? [Any] {
            body = arr.compactMap { $0 as? String }.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.map { "- \($0)" }.joined(separator: "\n")
        }
        if title.isEmpty && body.isEmpty {
            return .failure("I need some text (or a title) to put in the PDF.")
        }
        let preview = Self.preview(title: title, body: body)
        return .success(Doc(title: title, body: body, preview: preview))
    }

    static func build(_ doc: Doc) -> Data {
        let attr = attributed(doc)
        let data = NSMutableData()
        var media = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &media, nil) else {
            return Data()
        }
        let margin: CGFloat = 54
        let rect = CGRect(x: margin, y: margin, width: 612 - margin * 2, height: 792 - margin * 2)
        let setter = CTFramesetterCreateWithAttributedString(attr)
        var start: CFIndex = 0
        let total = attr.length
        var pages = 0
        while start < total || pages == 0 {
            ctx.beginPDFPage(nil)
            let path = CGPath(rect: rect, transform: nil)
            let frame = CTFramesetterCreateFrame(setter, CFRange(location: start, length: 0), path, nil)
            CTFrameDraw(frame, ctx)
            let vis = CTFrameGetVisibleStringRange(frame)
            ctx.endPDFPage()
            pages += 1
            if vis.length == 0 { break }
            start = vis.location + vis.length
            if pages > 40 { break }
        }
        ctx.closePDF()
        return data as Data
    }

    private static func attributed(_ doc: Doc) -> NSAttributedString {
        let out = NSMutableAttributedString()
        if !doc.title.isEmpty {
            out.append(NSAttributedString(string: doc.title + "\n\n", attributes: attrs(size: 22, bold: true, space: 8)))
        }
        if doc.body.isEmpty { return out }
        let lines = doc.body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        var i = 0
        while i < lines.count {
            let raw = lines[i]
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                out.append(NSAttributedString(string: "\n", attributes: attrs(size: 8, bold: false, space: 0)))
                i += 1
                continue
            }
            if let (size, text) = heading(trimmed) {
                out.append(inline(text + "\n", size: size, bold: true, space: 6))
                i += 1
                continue
            }
            if let item = bullet(trimmed) {
                out.append(inline("•  " + item + "\n", size: 12, bold: false, space: 3, indent: 18))
                i += 1
                continue
            }
            var para = trimmed
            i += 1
            while i < lines.count {
                let n = lines[i].trimmingCharacters(in: .whitespaces)
                if n.isEmpty || heading(n) != nil || bullet(n) != nil { break }
                para += " " + n
                i += 1
            }
            out.append(inline(para + "\n", size: 12, bold: false, space: 8))
        }
        return out
    }

    private static func heading(_ line: String) -> (CGFloat, String)? {
        if line.hasPrefix("### ") { return (14, String(line.dropFirst(4))) }
        if line.hasPrefix("## ") { return (16, String(line.dropFirst(3))) }
        if line.hasPrefix("# ") { return (20, String(line.dropFirst(2))) }
        return nil
    }

    private static func bullet(_ line: String) -> String? {
        if line.hasPrefix("- ") { return String(line.dropFirst(2)) }
        if line.hasPrefix("* ") { return String(line.dropFirst(2)) }
        if line.hasPrefix("• ") { return String(line.dropFirst(2)) }
        if let r = line.range(of: #"^\d+[.)]\s+"#, options: .regularExpression) {
            return String(line[r.upperBound...])
        }
        return nil
    }

    private static func inline(_ text: String, size: CGFloat, bold: Bool, space: CGFloat, indent: CGFloat = 0) -> NSAttributedString {
        let out = NSMutableAttributedString()
        var rest = text
        var curBold = bold
        var curItalic = false
        while !rest.isEmpty {
            if rest.hasPrefix("**") {
                curBold.toggle()
                rest = String(rest.dropFirst(2))
                continue
            }
            if rest.hasPrefix("__") {
                curBold.toggle()
                rest = String(rest.dropFirst(2))
                continue
            }
            if rest.hasPrefix("*") || rest.hasPrefix("_") {
                curItalic.toggle()
                rest = String(rest.dropFirst(1))
                continue
            }
            var end = rest.count
            for token in ["**", "__", "*", "_"] {
                if let r = rest.range(of: token) {
                    end = min(end, rest.distance(from: rest.startIndex, to: r.lowerBound))
                }
            }
            let piece = String(rest.prefix(end))
            out.append(NSAttributedString(string: piece, attributes: attrs(size: size, bold: curBold, italic: curItalic, space: space, indent: indent)))
            rest = String(rest.dropFirst(end))
        }
        return out
    }

    private static func attrs(size: CGFloat, bold: Bool, italic: Bool = false, space: CGFloat, indent: CGFloat = 0) -> [NSAttributedString.Key: Any] {
        let base = NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular)
        let font: NSFont
        if italic, let f = NSFont(descriptor: base.fontDescriptor.withSymbolicTraits(.italic), size: size) {
            font = f
        } else {
            font = base
        }
        let para = NSMutableParagraphStyle()
        para.paragraphSpacing = space
        para.lineSpacing = 2
        para.firstLineHeadIndent = indent
        para.headIndent = indent
        return [.font: font, .foregroundColor: NSColor.black, .paragraphStyle: para]
    }

    private static func preview(title: String, body: String) -> String {
        var lines: [String] = []
        if !title.isEmpty { lines.append("Title: \(title)") }
        let plain = body.replacingOccurrences(of: "\r\n", with: "\n")
        for line in plain.components(separatedBy: "\n") where lines.count < 12 {
            let t = line.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { lines.append(t) }
        }
        if lines.isEmpty { lines.append("(empty)") }
        var text = lines.joined(separator: "\n")
        if text.count > 700 { text = String(text.prefix(700)) + "…" }
        return text
    }

    private static func str(_ args: [String: Any], _ keys: [String]) -> String {
        for k in keys {
            if let s = args[k] as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return s }
        }
        return ""
    }
}

@MainActor
extension FileWrite {
    /// Plan a new PDF. Nothing is written until the user approves.
    static func planPdf(args: [String: Any]) -> PendingAction {
        switch PdfDoc.parse(args: args) {
        case .failure(let m):
            return .failed(kind: .createFile, summary: m)
        case .success(let doc):
            var raw = (args["path"] as? String ?? args["file"] as? String ?? args["filename"] as? String ?? args["save_path"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if raw.isEmpty {
                let base = doc.title.isEmpty ? "Untitled" : doc.title
                raw = base.replacingOccurrences(of: "/", with: "-") + ".pdf"
            }
            if (raw as NSString).pathExtension.lowercased() != "pdf" {
                raw = ((raw as NSString).deletingPathExtension) + ".pdf"
            }
            let dest: String
            switch target(raw) {
            case .failure(let m): return .failed(kind: .createFile, summary: m)
            case .success(let p): dest = p
            }
            if FileManager.default.fileExists(atPath: dest) {
                return .failed(kind: .createFile, summary: "\(AgentTools.short(dest)) already exists, so I did not touch it. Pick a new name, or use a different folder.")
            }
            let data = PdfDoc.build(doc)
            if data.isEmpty {
                return .failed(kind: .createFile, summary: "I could not build that PDF.")
            }
            var a = PendingAction(
                id: UUID(),
                kind: .createFile,
                title: "Create PDF \(AgentTools.short(dest))",
                summary: doc.preview + "\nNothing is written until you approve. Existing files are never overwritten.",
                transfers: [],
                warnings: [],
                phase: .pending,
                resultText: nil,
                undoID: nil,
                ensureFolder: (dest as NSString).deletingLastPathComponent
            )
            a.editPath = dest
            a.editData = data
            return a
        }
    }
}
