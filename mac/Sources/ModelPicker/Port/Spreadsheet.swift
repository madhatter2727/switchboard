import Foundation

/// Nov 18: build and read simple Excel (.xlsx) workbooks as a zip of XML, with no extra libraries.
/// Numbers and Excel open these files. Cells may be text, numbers, or formulas like =SUM(B2:B4).
enum Spreadsheet {
    struct Book {
        var title: String
        var headers: [String]
        var rows: [[String]]          // body only (no header)
        var totals: Bool
        /// The grid that will be written: header, body, optional totals row.
        var grid: [[String]] {
            var g = [headers]
            g.append(contentsOf: rows)
            if totals { g.append(totalsRow(headers: headers, rows: rows)) }
            return g
        }
        var preview: String {
            let g = grid
            let shown = g.prefix(8).map { $0.joined(separator: " | ") }.joined(separator: "\n")
            let more = g.count > 8 ? "\n… \(g.count - 8) more row(s)" : ""
            let tot = totals ? " plus a totals row with SUM formulas" : ""
            return "Sheet “\(title)”: \(headers.count) column(s), \(rows.count) data row(s)\(tot).\n\(shown)\(more)"
        }
    }

    /// Turn a model's arguments into a workbook. Headers and rows may be arrays or comma-separated text.
    static func parse(args: [String: Any]) -> Result<Book, String> {
        let title = firstString(args, ["title", "sheet", "sheet_name", "name"]).flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 } ?? "Sheet1"
        var headers = cells(args["headers"] ?? args["columns"] ?? args["column_names"])
        var rows = rowList(args["rows"] ?? args["data"] ?? args["cells"])
        if rows.isEmpty, let csv = firstString(args, ["csv", "tsv", "text", "content", "table"]) {
            let parsed = parseCSV(csv)
            if headers.isEmpty, let first = parsed.first { headers = first; rows = Array(parsed.dropFirst()) }
            else { rows = parsed }
        }
        if headers.isEmpty, let first = rows.first { headers = first; rows = Array(rows.dropFirst()) }
        headers = headers.map { $0.trimmingCharacters(in: .whitespaces) }
        rows = rows.map { pad($0, to: max(headers.count, $0.count)) }
        if headers.isEmpty { return .failure("Say the column headers and the rows to put in the spreadsheet.") }
        if rows.isEmpty { return .failure("Say at least one row of data for the spreadsheet.") }
        let width = max(headers.count, rows.map(\.count).max() ?? 0)
        headers = pad(headers, to: width)
        rows = rows.map { pad($0, to: width) }
        let totals: Bool = {
            if let b = args["totals"] as? Bool { return b }
            if let n = args["totals"] as? NSNumber { return n.boolValue }
            if let s = args["totals"] as? String { return ["true", "yes", "1", "on"].contains(s.lowercased()) }
            // If any body cell is a number, a totals row is usually what people want for a budget or table of amounts.
            return rows.contains { $0.contains(where: isNumber) }
        }()
        return .success(Book(title: String(safeSheetName(title).prefix(31)), headers: headers, rows: rows, totals: totals))
    }

    static func build(_ book: Book) -> Data {
        let sheet = sheetXML(book)
        let name = xml(safeSheetName(book.title))
        let files: [(String, String)] = [
            ("[Content_Types].xml", contentTypes),
            ("_rels/.rels", relsRoot),
            ("xl/workbook.xml", workbookXML(name: name)),
            ("xl/_rels/workbook.xml.rels", workbookRels),
            ("xl/styles.xml", stylesXML),
            ("xl/worksheets/sheet1.xml", sheet)
        ]
        return ZipStore.pack(files)
    }

    /// Read an .xlsx (or a .csv/.tsv) into a grid of display strings. Formulas show as written if no cached value.
    static func read(path: String) -> Result<[[String]], String> {
        let ext = (path as NSString).pathExtension.lowercased()
        if ext == "csv" || ext == "tsv" {
            guard let text = (try? String(contentsOfFile: path, encoding: .utf8))
                    ?? (try? String(contentsOfFile: path, encoding: .isoLatin1)) else {
                return .failure("Could not read that table as text.")
            }
            let grid = parseCSV(text, tab: ext == "tsv")
            return grid.isEmpty ? .failure("That table is empty.") : .success(grid)
        }
        if ext != "xlsx" { return .failure("That is not a spreadsheet I can open here.") }
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return .failure("Could not read that spreadsheet.")
        }
        guard let files = ZipStore.unpack(data) else {
            return .failure("That spreadsheet file is damaged or not a real .xlsx.")
        }
        let strings = sharedStrings(files)
        // Prefer the first worksheet path named in the workbook; fall back to sheet1.xml.
        let sheetPath = firstSheetPath(files) ?? "xl/worksheets/sheet1.xml"
        guard let xml = files[sheetPath] ?? files["/"+sheetPath] else {
            return .failure("That spreadsheet has no sheet I can read.")
        }
        return .success(parseSheet(xml, strings: strings))
    }

    static func text(from grid: [[String]]) -> String {
        grid.map { $0.joined(separator: "\t") }.joined(separator: "\n")
    }

    // ---- build helpers ----

    private static func totalsRow(headers: [String], rows: [[String]]) -> [String] {
        guard !headers.isEmpty else { return [] }
        let last = rows.count + 1          // 1-based header; data starts at row 2
        let firstData = 2
        return headers.enumerated().map { i, _ in
            if i == 0 { return "Total" }
            let col = columnName(i)
            let nums = rows.contains { row in row.indices.contains(i) && isNumber(row[i]) }
            return nums ? "=SUM(\(col)\(firstData):\(col)\(last))" : ""
        }
    }

    private static func sheetXML(_ book: Book) -> String {
        var xmls = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        xmls += "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><sheetData>"
        for (r, row) in book.grid.enumerated() {
            let rn = r + 1
            xmls += "<row r=\"\(rn)\">"
            for (c, raw) in row.enumerated() {
                let ref = columnName(c) + "\(rn)"
                xmls += cellXML(ref: ref, value: raw)
            }
            xmls += "</row>"
        }
        xmls += "</sheetData></worksheet>"
        return xmls
    }

    private static func cellXML(ref: String, value: String) -> String {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if v.hasPrefix("=") {
            let f = xml(String(v.dropFirst()))
            return "<c r=\"\(ref)\"><f>\(f)</f></c>"
        }
        if isNumber(v) {
            return "<c r=\"\(ref)\" t=\"n\"><v>\(v)</v></c>"
        }
        return "<c r=\"\(ref)\" t=\"inlineStr\"><is><t>\(xml(v))</t></is></c>"
    }

    static func columnName(_ index: Int) -> String {
        var n = index, s = ""
        repeat {
            s = String(UnicodeScalar(65 + n % 26)!) + s
            n = n / 26 - 1
        } while n >= 0
        return s
    }

    static func isNumber(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "")
        if t.isEmpty { return false }
        return Double(t) != nil
    }

    private static func safeSheetName(_ raw: String) -> String {
        let banned = CharacterSet(charactersIn: ":\\/?*[]")
        var s = raw.components(separatedBy: banned).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { s = "Sheet1" }
        return String(s.prefix(31))
    }

    private static func xml(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static let contentTypes = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
    <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
    <Default Extension="xml" ContentType="application/xml"/>
    <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
    <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
    <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
    </Types>
    """
    private static let relsRoot = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
    </Relationships>
    """
    private static func workbookXML(name: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <sheets><sheet name="\(name)" sheetId="1" r:id="rId1"/></sheets>
        </workbook>
        """
    }
    private static let workbookRels = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
    <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
    </Relationships>
    """
    private static let stylesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
    <fonts count="1"><font><sz val="12"/><name val="Calibri"/></font></fonts>
    <fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>
    <borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>
    <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
    <cellXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/></cellXfs>
    </styleSheet>
    """

    // ---- argument / CSV helpers ----

    private static func firstString(_ a: [String: Any], _ keys: [String]) -> String? {
        for k in keys {
            if let s = a[k] as? String, !s.isEmpty { return s }
        }
        return nil
    }
    private static func cells(_ raw: Any?) -> [String] {
        if let a = raw as? [String] { return a }
        if let a = raw as? [Any] { return a.map { String(describing: $0) } }
        if let s = raw as? String { return splitRow(s) }
        return []
    }
    private static func rowList(_ raw: Any?) -> [[String]] {
        if let s = raw as? String { return parseCSV(s) }
        guard let a = raw as? [Any] else { return [] }
        return a.map { item in
            if let row = item as? [Any] { return row.map { String(describing: $0) } }
            if let row = item as? [String] { return row }
            if let s = item as? String { return splitRow(s) }
            return [String(describing: item)]
        }
    }
    private static func pad(_ row: [String], to n: Int) -> [String] {
        if row.count >= n { return row }
        return row + Array(repeating: "", count: n - row.count)
    }
    /// Split one CSV/TSV row, honouring simple "quoted, commas".
    static func splitRow(_ line: String) -> [String] {
        let delim: Character = line.contains("\t") && !line.contains(",") ? "\t" : ","
        var out: [String] = [], cur = "", inQ = false, i = line.startIndex
        while i < line.endIndex {
            let ch = line[i]
            if ch == "\"" {
                let next = line.index(after: i)
                if inQ, next < line.endIndex, line[next] == "\"" { cur += "\""; i = next }
                else { inQ.toggle() }
            } else if ch == delim, !inQ {
                out.append(cur.trimmingCharacters(in: .whitespaces)); cur = ""
            } else { cur.append(ch) }
            i = line.index(after: i)
        }
        out.append(cur.trimmingCharacters(in: .whitespaces))
        return out
    }
    static func parseCSV(_ text: String, tab: Bool = false) -> [[String]] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        return normalized.split(separator: "\n", omittingEmptySubsequences: false)
            .map { String($0) }
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { tab ? $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) : splitRow($0) }
    }

    // ---- xlsx read ----

    private static func firstSheetPath(_ files: [String: String]) -> String? {
        guard let wb = files["xl/workbook.xml"] ?? files["/xl/workbook.xml"] else { return nil }
        // r:id="rId1" ... look up Target in workbook rels
        guard let id = firstMatch(wb, pattern: "r:id=\"(rId[0-9]+)\""),
              let rels = files["xl/_rels/workbook.xml.rels"] ?? files["/xl/_rels/workbook.xml.rels"],
              let target = firstMatch(rels, pattern: "Id=\"\(id)\"[^>]*Target=\"([^\"]+)\"" )
                ?? firstMatch(rels, pattern: "Target=\"([^\"]+)\"[^>]*Id=\"\(id)\"")
        else { return nil }
        if target.hasPrefix("/") { return String(target.dropFirst()) }
        if target.hasPrefix("xl/") { return target }
        return "xl/" + target
    }
    private static func sharedStrings(_ files: [String: String]) -> [String] {
        guard let xml = files["xl/sharedStrings.xml"] ?? files["/xl/sharedStrings.xml"] else { return [] }
        var out: [String] = []
        // Each <si>…</si> may contain one or more <t> runs.
        let sis = matches(xml, pattern: "<si[ >][\\s\\S]*?</si>")
        for si in sis {
            let ts = matches(si, pattern: "<t[^>]*>([\\s\\S]*?)</t>")
            out.append(ts.map { unescape($0) }.joined())
        }
        return out
    }
    private static func parseSheet(_ xml: String, strings: [String]) -> [[String]] {
        var grid: [[String]] = []
        let rows = matches(xml, pattern: "<row[ >][\\s\\S]*?</row>")
        for row in rows {
            let rn = Int(firstMatch(row, pattern: " r=\"([0-9]+)\"") ?? "") ?? (grid.count + 1)
            while grid.count < rn { grid.append([]) }
            var cells: [String] = []
            // cells: <c r="A1" …>…</c> or self-closing
            let cs = matches(row, pattern: "<c[ ][^>]*?(?:/>|>[\\s\\S]*?</c>)")
            for c in cs {
                let ref = firstMatch(c, pattern: " r=\"([A-Z]+[0-9]+)\"") ?? ""
                let col = columnIndex(ref.filter { $0.isLetter }) ?? cells.count
                while cells.count < col { cells.append("") }
                cells.append(cellValue(c, strings: strings))
                if cells.count == col { /* already appended */ }
            }
            grid[rn - 1] = cells
        }
        return grid.filter { !$0.allSatisfy(\.isEmpty) }
    }
    private static func cellValue(_ c: String, strings: [String]) -> String {
        let t = firstMatch(c, pattern: " t=\"([^\"]+)\"" ) ?? "n"
        if let f = firstMatch(c, pattern: "<f[^>]*>([\\s\\S]*?)</f>") {
            if let v = firstMatch(c, pattern: "<v[^>]*>([\\s\\S]*?)</v>"), !v.isEmpty {
                return unescape(v)
            }
            return "=" + unescape(f)
        }
        if t == "s", let v = firstMatch(c, pattern: "<v[^>]*>([\\s\\S]*?)</v>"), let i = Int(v), strings.indices.contains(i) {
            return strings[i]
        }
        if t == "inlineStr" {
            let ts = matches(c, pattern: "<t[^>]*>([\\s\\S]*?)</t>")
            return ts.map { unescape($0) }.joined()
        }
        if let v = firstMatch(c, pattern: "<v[^>]*>([\\s\\S]*?)</v>") { return unescape(v) }
        return ""
    }
    private static func columnIndex(_ letters: String) -> Int? {
        guard !letters.isEmpty else { return nil }
        var n = 0
        for ch in letters.uppercased() {
            guard let u = ch.asciiValue, u >= 65, u <= 90 else { return nil }
            n = n * 26 + Int(u - 64)
        }
        return n - 1
    }
    private static func unescape(_ s: String) -> String {
        s.replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
    }
    private static func firstMatch(_ s: String, pattern: String) -> String? {
        matches(s, pattern: pattern).first
    }
    private static func matches(_ s: String, pattern: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }
        let all = NSRange(s.startIndex..., in: s)
        return re.matches(in: s, range: all).compactMap { m in
            let g = m.numberOfRanges > 1 && m.range(at: 1).location != NSNotFound ? 1 : 0
            guard let r = Range(m.range(at: g), in: s) else { return nil }
            return String(s[r])
        }
    }
}

/// Uncompressed (STORE) zip, enough for Office XML packages. Also unpacks STORE and DEFLATE entries.
enum ZipStore {
    static func pack(_ files: [(String, String)]) -> Data {
        var locals = Data(), central = Data(), offset: UInt32 = 0
        for (name, body) in files {
            let nameData = Data(name.utf8)
            let data = Data(body.utf8)
            let crc = crc32(data)
            let size = UInt32(data.count)
            var local = Data()
            local.append(contentsOf: u32(0x04034b50))
            local.append(contentsOf: u16(20))
            local.append(contentsOf: u16(0))
            local.append(contentsOf: u16(0))       // STORE
            local.append(contentsOf: u16(0))
            local.append(contentsOf: u16(0))
            local.append(contentsOf: u32(crc))
            local.append(contentsOf: u32(size))
            local.append(contentsOf: u32(size))
            local.append(contentsOf: u16(UInt16(nameData.count)))
            local.append(contentsOf: u16(0))
            local.append(nameData)
            local.append(data)
            var cen = Data()
            cen.append(contentsOf: u32(0x02014b50))
            cen.append(contentsOf: u16(20))
            cen.append(contentsOf: u16(20))
            cen.append(contentsOf: u16(0))
            cen.append(contentsOf: u16(0))
            cen.append(contentsOf: u16(0))
            cen.append(contentsOf: u16(0))
            cen.append(contentsOf: u32(crc))
            cen.append(contentsOf: u32(size))
            cen.append(contentsOf: u32(size))
            cen.append(contentsOf: u16(UInt16(nameData.count)))
            cen.append(contentsOf: u16(0))
            cen.append(contentsOf: u16(0))
            cen.append(contentsOf: u16(0))
            cen.append(contentsOf: u16(0))
            cen.append(contentsOf: u32(0))
            cen.append(contentsOf: u32(offset))
            cen.append(nameData)
            offset += UInt32(local.count)
            locals.append(local)
            central.append(cen)
        }
        var end = Data()
        end.append(contentsOf: u32(0x06054b50))
        end.append(contentsOf: u16(0))
        end.append(contentsOf: u16(0))
        end.append(contentsOf: u16(UInt16(files.count)))
        end.append(contentsOf: u16(UInt16(files.count)))
        end.append(contentsOf: u32(UInt32(central.count)))
        end.append(contentsOf: u32(offset))
        end.append(contentsOf: u16(0))
        var out = Data()
        out.append(locals)
        out.append(central)
        out.append(end)
        return out
    }

    /// Returns path → UTF-8 text for XML/rels entries. Supports STORE and DEFLATE.
    static func unpack(_ data: Data) -> [String: String]? {
        var out: [String: String] = [:]
        var i = 0
        let bytes = [UInt8](data)
        while i + 30 <= bytes.count {
            let sig = u32le(bytes, i)
            if sig == 0x02014b50 || sig == 0x06054b50 { break }   // central dir / EOCD
            guard sig == 0x04034b50 else { return out.isEmpty ? nil : out }
            let method = Int(u16le(bytes, i + 8))
            let comp = Int(u32le(bytes, i + 18))
            let uncomp = Int(u32le(bytes, i + 22))
            let nlen = Int(u16le(bytes, i + 26))
            let elen = Int(u16le(bytes, i + 28))
            let nameStart = i + 30
            guard nameStart + nlen + elen + comp <= bytes.count else { return nil }
            let name = String(bytes: bytes[nameStart ..< nameStart + nlen], encoding: .utf8) ?? ""
            let payload = Data(bytes[nameStart + nlen + elen ..< nameStart + nlen + elen + comp])
            let raw: Data?
            if method == 0 { raw = payload }
            else if method == 8 { raw = inflate(payload, expected: uncomp) }
            else { raw = nil }
            if let raw, let text = String(data: raw, encoding: .utf8) { out[name] = text }
            i = nameStart + nlen + elen + comp
        }
        return out
    }

    /// Pull named binary entries (STORE or DEFLATE) out of a zip. Used for iWork Preview.pdf.
    static func unpackData(_ data: Data, names: [String]) -> Data? {
        let want = Set(names)
        var i = 0
        let bytes = [UInt8](data)
        while i + 30 <= bytes.count {
            let sig = u32le(bytes, i)
            if sig == 0x02014b50 || sig == 0x06054b50 { break }
            guard sig == 0x04034b50 else { return nil }
            let method = Int(u16le(bytes, i + 8))
            let comp = Int(u32le(bytes, i + 18))
            let uncomp = Int(u32le(bytes, i + 22))
            let nlen = Int(u16le(bytes, i + 26))
            let elen = Int(u16le(bytes, i + 28))
            let nameStart = i + 30
            guard nameStart + nlen + elen + comp <= bytes.count else { return nil }
            let name = String(bytes: bytes[nameStart ..< nameStart + nlen], encoding: .utf8) ?? ""
            let payload = Data(bytes[nameStart + nlen + elen ..< nameStart + nlen + elen + comp])
            if want.contains(name) {
                if method == 0 { return payload }
                if method == 8 { return inflate(payload, expected: uncomp) }
                return nil
            }
            i = nameStart + nlen + elen + comp
        }
        return nil
    }

    private static func inflate(_ data: Data, expected: Int) -> Data? {
        // zlib / raw deflate via Compression is overkill to import if we can use NSData; on Apple
        // platforms, withBytesNoCopy + compression_decode isn't needed: use the built-in
        // `data.unzip` isn't available. Use zlib through Compression framework... actually
        // Foundation on Apple has no public inflate. We'll use a tiny wrapper below.
        Inflate.raw(data, expected: expected)
    }
    private static func u16(_ v: UInt16) -> [UInt8] { [UInt8(v & 0xff), UInt8((v >> 8) & 0xff)] }
    private static func u32(_ v: UInt32) -> [UInt8] {
        [UInt8(v & 0xff), UInt8((v >> 8) & 0xff), UInt8((v >> 16) & 0xff), UInt8((v >> 24) & 0xff)]
    }
    private static func u16le(_ b: [UInt8], _ i: Int) -> UInt16 {
        UInt16(b[i]) | (UInt16(b[i+1]) << 8)
    }
    private static func u32le(_ b: [UInt8], _ i: Int) -> UInt32 {
        UInt32(b[i]) | (UInt32(b[i+1]) << 8) | (UInt32(b[i+2]) << 16) | (UInt32(b[i+3]) << 24)
    }
    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xffffffff
        for byte in data { crc = crc32Table[Int((crc ^ UInt32(byte)) & 0xff)] ^ (crc >> 8) }
        return crc ^ 0xffffffff
    }
    private static let crc32Table: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 { c = (c & 1) != 0 ? (0xedb88320 ^ (c >> 1)) : (c >> 1) }
            return c
        }
    }()
}

/// Raw DEFLATE (RFC 1951) inflate, used only when reading a foreign .xlsx that compressed its XML.
/// Our own files are written STORE, so this is the fallback.
enum Inflate {
    static func raw(_ data: Data, expected: Int) -> Data? {
        #if canImport(Compression)
        return compact(data, expected: expected)
        #else
        return nil
        #endif
    }
}

import Compression

extension Inflate {
    static func compact(_ data: Data, expected: Int) -> Data? {
        if data.isEmpty { return Data() }
        let dstCap = max(expected, data.count * 8, 64)
        var dst = Data(count: dstCap)
        let n: Int = data.withUnsafeBytes { src in
            dst.withUnsafeMutableBytes { out in
                guard let s = src.bindMemory(to: UInt8.self).baseAddress,
                      let d = out.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(d, dstCap, s, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        // COMPRESSION_ZLIB wraps a zlib header; Office uses raw deflate. Try raw if zlib failed.
        if n > 0 { dst.count = n; return dst }
        var dst2 = Data(count: dstCap)
        let n2: Int = data.withUnsafeBytes { src in
            dst2.withUnsafeMutableBytes { out in
                guard let s = src.bindMemory(to: UInt8.self).baseAddress,
                      let d = out.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(d, dstCap, s, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        if n2 > 0 { dst2.count = n2; return dst2 }
        // Try with a zlib wrapper around raw deflate (CMF/FLG).
        var wrapped = Data([0x78, 0x01])
        wrapped.append(data)
        var dst3 = Data(count: dstCap)
        let n3: Int = wrapped.withUnsafeBytes { src in
            dst3.withUnsafeMutableBytes { out in
                guard let s = src.bindMemory(to: UInt8.self).baseAddress,
                      let d = out.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(d, dstCap, s, wrapped.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard n3 > 0 else { return nil }
        dst3.count = n3
        return dst3
    }
}


@MainActor
extension FileWrite {
    /// Plan a new .xlsx. Nothing is written until the user approves.
    static func planSpreadsheet(args: [String: Any]) -> PendingAction {
        switch Spreadsheet.parse(args: args) {
        case .failure(let m):
            return .failed(kind: .createFile, summary: m)
        case .success(let book):
            var raw = (args["path"] as? String ?? args["file"] as? String ?? args["filename"] as? String ?? args["save_path"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if raw.isEmpty { raw = book.title + ".xlsx" }
            if (raw as NSString).pathExtension.lowercased() != "xlsx" {
                raw = ((raw as NSString).deletingPathExtension) + ".xlsx"
            }
            let dest: String
            switch target(raw) {
            case .failure(let m): return .failed(kind: .createFile, summary: m)
            case .success(let p): dest = p
            }
            if FileManager.default.fileExists(atPath: dest) {
                return .failed(kind: .createFile, summary: "\(AgentTools.short(dest)) already exists, so I did not touch it. Pick a new name, or use a different folder.")
            }
            let data = Spreadsheet.build(book)
            var a = PendingAction(
                id: UUID(),
                kind: .createFile,
                title: "Create spreadsheet \(AgentTools.short(dest))",
                summary: book.preview + "\nNothing is written until you approve. Existing files are never overwritten.",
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

    /// Write a brand-new file that was approved (spreadsheet, later PDF or a slide deck). Never overwrites.
    static func runNewFile(_ action: PendingAction) -> PendingAction {
        var action = action
        guard let raw = action.editPath, let data = action.editData, case .success(let path) = PathGuard.accept(raw) else {
            action.phase = .failed; action.resultText = "That path is no longer allowed."; return action
        }
        if FileManager.default.fileExists(atPath: path) {
            action.phase = .failed; action.resultText = "\(AgentTools.short(path)) already exists, so nothing was written."; return action
        }
        let parent = (path as NSString).deletingLastPathComponent
        var made: [String] = []
        var walk = parent
        let fm = FileManager.default
        while !fm.fileExists(atPath: walk) { made.insert(walk, at: 0); walk = (walk as NSString).deletingLastPathComponent }
        do { try fm.createDirectory(atPath: parent, withIntermediateDirectories: true) } catch {
            action.phase = .failed; action.resultText = "Could not make the folder \(AgentTools.short(parent)): \(error.localizedDescription)"; return action
        }
        do { try data.write(to: URL(fileURLWithPath: path), options: .withoutOverwriting) } catch {
            action.phase = .failed; action.resultText = "Could not create \(AgentTools.short(path)): \(error.localizedDescription)"; return action
        }
        let steps = [UndoStep(op: "trash", from: nil, to: nil, path: path)] + made.reversed().map { UndoStep(op: "removeEmptyFolder", from: nil, to: nil, path: $0) }
        guard let id = UndoLog.record(kind: "createFile", summary: "Create \(AgentTools.short(path))", steps: steps) else {
            try? fm.removeItem(atPath: path)
            action.phase = .failed; action.resultText = "Could not save the undo log, so I did not keep the file."; return action
        }
        action.phase = .done
        action.undoID = id
        action.editPath = path
        let ext = (path as NSString).pathExtension.lowercased()
        let hint: String
        switch ext {
        case "xlsx", "xls":
            hint = "They have an Open in chat button (to see the table here) and an Open in Finder button. They can say \"undo\" to move it to the Trash. Numbers or Excel will open it."
        case "pdf":
            hint = "They have an Open in chat button (to read it here) and an Open in Finder button. They can say \"undo\" to move it to the Trash. Preview will open it."
        case "pptx", "key":
            hint = "They have an Open in chat button (to see the slides here) and an Open in Finder button. They can say \"undo\" to move it to the Trash. Keynote will open it."
        default:
            hint = "They have an Open in chat button and an Open in Finder button. They can say \"undo\" to move it to the Trash."
        }
        action.resultText = "DONE: created \(AgentTools.short(path)). Tell the user it is done and where it is. " + hint
        return action
    }
}
