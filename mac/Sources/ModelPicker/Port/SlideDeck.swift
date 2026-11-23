import Foundation

/// A simple PowerPoint (.pptx) deck: a title plus bullet slides. Keynote opens it.
enum SlideDeck {
    struct Slide {
        var title: String
        var bullets: [String]
    }

    struct Deck {
        var title: String
        var slides: [Slide]
        var preview: String
    }

    static func parse(args: [String: Any]) -> Result<Deck, String> {
        let deckTitle = str(args, ["title", "deck", "name", "heading"]).trimmingCharacters(in: .whitespacesAndNewlines)
        var slides = slidesFrom(args)
        if slides.isEmpty {
            let body = str(args, ["text", "content", "markdown", "md", "body"])
            if !body.isEmpty { slides = slidesFromMarkdown(body, fallbackTitle: deckTitle) }
        }
        if slides.isEmpty && !deckTitle.isEmpty {
            slides = [Slide(title: deckTitle, bullets: [])]
        }
        if slides.isEmpty {
            return .failure("I need a title or some slides to put in the slideshow.")
        }
        if !deckTitle.isEmpty, slides.first?.title.caseInsensitiveCompare(deckTitle) != .orderedSame {
            slides.insert(Slide(title: deckTitle, bullets: []), at: 0)
        }
        let title = deckTitle.isEmpty ? slides[0].title : deckTitle
        let preview = previewText(title: title, slides: slides)
        return .success(Deck(title: title, slides: slides, preview: preview))
    }

    static func build(_ deck: Deck) -> Data {
        var files: [(String, String)] = []
        let n = deck.slides.count
        var overrides = [
            override("/ppt/presentation.xml", "application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"),
            override("/ppt/slideMasters/slideMaster1.xml", "application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"),
            override("/ppt/slideLayouts/slideLayout1.xml", "application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"),
            override("/ppt/theme/theme1.xml", "application/vnd.openxmlformats-officedocument.theme+xml")
        ]
        for i in 1...n {
            overrides.append(override("/ppt/slides/slide\(i).xml", "application/vnd.openxmlformats-officedocument.presentationml.slide+xml"))
        }
        files.append(("[Content_Types].xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
        <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
        <Default Extension="xml" ContentType="application/xml"/>
        \(overrides.joined(separator: "\n"))
        </Types>
        """))
        files.append(("_rels/.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>
        </Relationships>
        """))
        var sldIds: [String] = []
        var rels = [rel("rId1", "http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster", "slideMasters/slideMaster1.xml")]
        for i in 1...n {
            sldIds.append("<p:sldId id=\"\(255 + i)\" r:id=\"rId\(i + 1)\"/>")
            rels.append(rel("rId\(i + 1)", "http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide", "slides/slide\(i).xml"))
        }
        files.append(("ppt/presentation.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
        <p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>
        <p:sldIdLst>\(sldIds.joined())</p:sldIdLst>
        <p:sldSz cx="9144000" cy="5143500"/>
        <p:notesSz cx="6858000" cy="9144000"/>
        </p:presentation>
        """))
        files.append(("ppt/_rels/presentation.xml.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        \(rels.joined(separator: "\n"))
        </Relationships>
        """))
        files.append(("ppt/theme/theme1.xml", themeXML))
        files.append(("ppt/slideMasters/slideMaster1.xml", masterXML))
        files.append(("ppt/slideMasters/_rels/slideMaster1.xml.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
        <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>
        </Relationships>
        """))
        files.append(("ppt/slideLayouts/slideLayout1.xml", layoutXML))
        files.append(("ppt/slideLayouts/_rels/slideLayout1.xml.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>
        </Relationships>
        """))
        let slideRel = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
        </Relationships>
        """
        for (i, slide) in deck.slides.enumerated() {
            files.append(("ppt/slides/slide\(i + 1).xml", slideXML(slide)))
            files.append(("ppt/slides/_rels/slide\(i + 1).xml.rels", slideRel))
        }
        return ZipStore.pack(files.map { ($0.0, tidy($0.1)) })
    }

    /// Pull title and bullet text from a .pptx (or a .ppt if it happens to be OOXML).
    static func read(path: String) -> Result<String, String> {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return .failure("Couldn't open \(AgentTools.short(path)).")
        }
        return read(data: data)
    }

    static func read(data: Data) -> Result<String, String> {
        guard let files = ZipStore.unpack(data) else {
            return .failure("That file isn't a PowerPoint I can read.")
        }
        let names = files.keys.filter { $0.range(of: #"^ppt/slides/slide\d+\.xml$"#, options: .regularExpression) != nil }
            .sorted { n1, n2 in
                let a = Int(n1.filter(\.isNumber)) ?? 0
                let b = Int(n2.filter(\.isNumber)) ?? 0
                return a < b
            }
        if names.isEmpty { return .failure("That presentation has no slides I can read.") }
        var out: [String] = []
        for (i, name) in names.enumerated() {
            let texts = textNodes(in: files[name] ?? "")
            let title = texts.first ?? "Slide \(i + 1)"
            var block = "Slide \(i + 1): \(title)"
            for b in texts.dropFirst() where !b.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                block += "\n- \(b)"
            }
            out.append(block)
        }
        return .success(out.joined(separator: "\n\n"))
    }

    // MARK: - parse helpers

    private static func slidesFrom(_ args: [String: Any]) -> [Slide] {
        if let slides = decodeSlideList(args["slides"]) ?? decodeSlideList(args["pages"]) {
            return slides
        }
        return []
    }

    /// Accept an array, a single slide, a markdown/plaintext block, or a JSON array encoded as a string.
    private static func decodeSlideList(_ raw: Any?) -> [Slide]? {
        guard let raw else { return nil }
        if let arr = raw as? [Any] {
            let slides = arr.compactMap(slide(from:))
            return slides.isEmpty ? nil : slides
        }
        if let d = raw as? [String: Any] {
            if let s = slide(from: d) { return [s] }
            return nil
        }
        if let s = raw as? String {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty { return nil }
            if let data = t.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data),
               let nested = decodeSlideList(obj) {
                return nested
            }
            let md = slidesFromMarkdown(t, fallbackTitle: "")
            if md.count >= 2 { return md }
            let block = slideFromBlock(t)
            if !block.title.isEmpty || !block.bullets.isEmpty { return [block] }
        }
        return nil
    }

    private static func slide(from raw: Any) -> Slide? {
        if let s = raw as? String {
            let parsed = slideFromBlock(s)
            return parsed.title.isEmpty && parsed.bullets.isEmpty ? nil : parsed
        }
        if let d = raw as? [String: Any] {
            let title = str(d, ["title", "heading", "name", "slide"])
            var bullets: [String] = []
            if let arr = d["bullets"] as? [Any] ?? d["items"] as? [Any] ?? d["points"] as? [Any] {
                bullets = arr.compactMap { $0 as? String }.map { trimBullet($0) }.filter { !$0.isEmpty }
            } else if let s = d["bullets"] as? String ?? d["text"] as? String ?? d["content"] as? String {
                bullets = s.components(separatedBy: .newlines).map { trimBullet($0) }.filter { !$0.isEmpty }
            }
            if title.isEmpty && bullets.isEmpty { return nil }
            return Slide(title: title.isEmpty ? "Slide" : title, bullets: bullets)
        }
        return nil
    }

    private static func slidesFromMarkdown(_ text: String, fallbackTitle: String) -> [Slide] {
        var slides: [Slide] = []
        var title = fallbackTitle
        var bullets: [String] = []
        var started = false
        func flush() {
            if started || !title.isEmpty || !bullets.isEmpty {
                let t = title.isEmpty ? "Slide" : title
                slides.append(Slide(title: t, bullets: bullets))
            }
            title = ""; bullets = []; started = true
        }
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var seenH1 = false
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("# ") && !line.hasPrefix("## ") {
                let h = String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                if !seenH1 && slides.isEmpty && bullets.isEmpty && title.isEmpty {
                    title = h; seenH1 = true
                } else {
                    flush(); title = h
                }
                continue
            }
            if line.hasPrefix("## ") {
                flush()
                title = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                continue
            }
            if line.isEmpty { continue }
            bullets.append(trimBullet(line))
        }
        if started || !title.isEmpty || !bullets.isEmpty { flush() }
        return slides
    }

    private static func slideFromBlock(_ text: String) -> Slide {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let first = lines.first else { return Slide(title: "", bullets: []) }
        let title = first.hasPrefix("#") ? first.replacingOccurrences(of: "^#+\\s*", with: "", options: .regularExpression) : first
        let bullets = lines.dropFirst().map { trimBullet($0) }.filter { !$0.isEmpty }
        return Slide(title: title, bullets: bullets)
    }

    private static func trimBullet(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("- ") || t.hasPrefix("* ") || t.hasPrefix("• ") { t = String(t.dropFirst(2)) }
        if let r = t.range(of: #"^\d+[.)]\s+"#, options: .regularExpression) { t = String(t[r.upperBound...]) }
        return t.trimmingCharacters(in: .whitespaces)
    }

    private static func previewText(title: String, slides: [Slide]) -> String {
        var lines = ["“\(title)”: \(slides.count) slide(s)."]
        for (i, s) in slides.prefix(8).enumerated() {
            var row = "Slide \(i + 1): \(s.title)"
            if !s.bullets.isEmpty { row += " — " + s.bullets.prefix(3).joined(separator: "; ") }
            lines.append(row)
        }
        if slides.count > 8 { lines.append("…and \(slides.count - 8) more.") }
        return lines.joined(separator: "\n")
    }

    private static func str(_ args: [String: Any], _ keys: [String]) -> String {
        for k in keys {
            if let s = args[k] as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return s }
        }
        return ""
    }

    // MARK: - XML

    private static func xml(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func tidy(_ s: String) -> String {
        s.split(separator: "\n", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
    }

    private static func override(_ part: String, _ type: String) -> String {
        "<Override PartName=\"\(part)\" ContentType=\"\(type)\"/>"
    }

    private static func rel(_ id: String, _ type: String, _ target: String) -> String {
        "<Relationship Id=\"\(id)\" Type=\"\(type)\" Target=\"\(target)\"/>"
    }

    private static func slideXML(_ slide: Slide) -> String {
        let titleP = "<a:p>" + (slide.title.isEmpty ? "" : run(slide.title)) + "</a:p>"
        let body: String
        if slide.bullets.isEmpty {
            body = "<a:p><a:endParaRPr lang=\"en-US\"/></a:p>"
        } else {
            body = slide.bullets.map { "<a:p><a:pPr lvl=\"0\"/><a:buFont typeface=\"Arial\"/><a:buChar char=\"•\"/>\(run($0))</a:p>" }.joined()
        }
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
        <p:cSld>
        <p:spTree>
        <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
        <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
        <p:sp>
        <p:nvSpPr><p:cNvPr id="2" name="Title 1"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>
        <p:spPr/>
        <p:txBody><a:bodyPr/><a:lstStyle/>\(titleP)</p:txBody>
        </p:sp>
        <p:sp>
        <p:nvSpPr><p:cNvPr id="3" name="Content Placeholder 2"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr>
        <p:spPr/>
        <p:txBody><a:bodyPr/><a:lstStyle/>\(body)</p:txBody>
        </p:sp>
        </p:spTree>
        </p:cSld>
        <p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
        </p:sld>
        """
    }

    private static func run(_ text: String) -> String {
        "<a:r><a:rPr lang=\"en-US\" dirty=\"0\"/><a:t>\(xml(text))</a:t></a:r>"
    }

    private static func textNodes(in xml: String) -> [String] {
        var out: [String] = []
        var rest = xml
        while let start = rest.range(of: "<a:t"), let openEnd = rest[start.lowerBound...].range(of: ">") {
            let after = openEnd.upperBound
            guard let close = rest[after...].range(of: "</a:t>") else { break }
            let raw = String(rest[after..<close.lowerBound])
            out.append(unescape(raw))
            rest = String(rest[close.upperBound...])
        }
        return out
    }

    private static func unescape(_ s: String) -> String {
        s.replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    private static let themeXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Switchboard">
    <a:themeElements>
    <a:clrScheme name="Switchboard">
    <a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1>
    <a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1>
    <a:dk2><a:srgbClr val="1F4E79"/></a:dk2>
    <a:lt2><a:srgbClr val="EEECE1"/></a:lt2>
    <a:accent1><a:srgbClr val="2E75B6"/></a:accent1>
    <a:accent2><a:srgbClr val="C00000"/></a:accent2>
    <a:accent3><a:srgbClr val="548235"/></a:accent3>
    <a:accent4><a:srgbClr val="BF8F00"/></a:accent4>
    <a:accent5><a:srgbClr val="7030A0"/></a:accent5>
    <a:accent6><a:srgbClr val="C65911"/></a:accent6>
    <a:hlink><a:srgbClr val="0563C1"/></a:hlink>
    <a:folHlink><a:srgbClr val="954F72"/></a:folHlink>
    </a:clrScheme>
    <a:fontScheme name="Switchboard">
    <a:majorFont><a:latin typeface="Calibri Light"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>
    <a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont>
    </a:fontScheme>
    <a:fmtScheme name="Switchboard">
    <a:fillStyleLst>
    <a:solidFill><a:schemeClr val="phClr"/></a:solidFill>
    <a:solidFill><a:schemeClr val="phClr"/></a:solidFill>
    <a:solidFill><a:schemeClr val="phClr"/></a:solidFill>
    </a:fillStyleLst>
    <a:lnStyleLst>
    <a:ln w="12700" cap="flat" cmpd="sng" algn="ctr"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:prstDash val="solid"/></a:ln>
    <a:ln w="25400" cap="flat" cmpd="sng" algn="ctr"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:prstDash val="solid"/></a:ln>
    <a:ln w="38100" cap="flat" cmpd="sng" algn="ctr"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:prstDash val="solid"/></a:ln>
    </a:lnStyleLst>
    <a:effectStyleLst>
    <a:effectStyle><a:effectLst/></a:effectStyle>
    <a:effectStyle><a:effectLst/></a:effectStyle>
    <a:effectStyle><a:effectLst/></a:effectStyle>
    </a:effectStyleLst>
    <a:bgFillStyleLst>
    <a:solidFill><a:schemeClr val="phClr"/></a:solidFill>
    <a:solidFill><a:schemeClr val="phClr"/></a:solidFill>
    <a:solidFill><a:schemeClr val="phClr"/></a:solidFill>
    </a:bgFillStyleLst>
    </a:fmtScheme>
    </a:themeElements>
    </a:theme>
    """

    private static let masterXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
    <p:cSld>
    <p:bg><p:bgRef idx="1001"><a:schemeClr val="lt1"/></p:bgRef></p:bg>
    <p:spTree>
    <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
    <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
    <p:sp>
    <p:nvSpPr><p:cNvPr id="2" name="Title Placeholder 1"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>
    <p:spPr><a:xfrm><a:off x="457200" y="274638"/><a:ext cx="8229600" cy="1143000"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr>
    <p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:endParaRPr lang="en-US"/></a:p></p:txBody>
    </p:sp>
    <p:sp>
    <p:nvSpPr><p:cNvPr id="3" name="Body Placeholder 2"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr>
    <p:spPr><a:xfrm><a:off x="457200" y="1600200"/><a:ext cx="8229600" cy="4525963"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr>
    <p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:endParaRPr lang="en-US"/></a:p></p:txBody>
    </p:sp>
    </p:spTree>
    </p:cSld>
    <p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>
    <p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>
    </p:sldMaster>
    """

    private static let layoutXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="titleAndContent" preserve="1">
    <p:cSld name="Title and Content">
    <p:spTree>
    <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
    <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
    <p:sp>
    <p:nvSpPr><p:cNvPr id="2" name="Title 1"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>
    <p:spPr/>
    <p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:endParaRPr lang="en-US"/></a:p></p:txBody>
    </p:sp>
    <p:sp>
    <p:nvSpPr><p:cNvPr id="3" name="Content Placeholder 2"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr>
    <p:spPr/>
    <p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:endParaRPr lang="en-US"/></a:p></p:txBody>
    </p:sp>
    </p:spTree>
    </p:cSld>
    <p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
    </p:sldLayout>
    """
}

@MainActor
extension FileWrite {
    /// Plan a new .pptx. Nothing is written until the user approves.
    static func planSlideshow(args: [String: Any]) -> PendingAction {
        switch SlideDeck.parse(args: args) {
        case .failure(let m):
            return .failed(kind: .createFile, summary: m)
        case .success(let deck):
            var raw = (args["path"] as? String ?? args["file"] as? String ?? args["filename"] as? String ?? args["save_path"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if raw.isEmpty {
                let base = deck.title.isEmpty ? "Slideshow" : deck.title
                raw = base.replacingOccurrences(of: "/", with: "-") + ".pptx"
            }
            let ext = (raw as NSString).pathExtension.lowercased()
            var askedKey = false
            if ext == "key" {
                askedKey = true
                raw = ((raw as NSString).deletingPathExtension) + ".pptx"
            } else if ext != "pptx" && ext != "ppt" {
                raw = ((raw as NSString).deletingPathExtension) + ".pptx"
            }
            let dest: String
            switch target(raw) {
            case .failure(let m): return .failed(kind: .createFile, summary: m)
            case .success(let p): dest = p
            }
            if FileManager.default.fileExists(atPath: dest) {
                let keyNote = askedKey ? " You asked for a Keynote .key file; Switchboard would have saved a PowerPoint instead as \(AgentTools.short(dest)), but that file already exists. I did not touch it or write a .key." : ""
                return .failed(kind: .createFile, summary: "\(AgentTools.short(dest)) already exists, so I did not touch it.\(keyNote) Pick a new name, or use a different folder.")
            }
            let data = SlideDeck.build(deck)
            if data.isEmpty {
                return .failed(kind: .createFile, summary: "I could not build that slideshow.")
            }
            var warning = ""
            if askedKey {
                warning = "You asked for a Keynote .key file. Switchboard cannot write a native .key, so this will save a PowerPoint at \(AgentTools.short(dest)) that Keynote can open. It will not create or overwrite a .key with the same name.\n"
            }
            var a = PendingAction(
                id: UUID(),
                kind: .createFile,
                title: "Create slideshow \(AgentTools.short(dest))",
                summary: warning + deck.preview + "\nNothing is written until you approve. Existing files are never overwritten. Keynote or PowerPoint will open this file.",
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
