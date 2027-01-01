import Foundation

/// Looks at one page.
struct Look {
    private typealias Words = (text: String, at: Int)

    private let html: [UInt8]
    private let folder: String?
    private let root: String?
    private var tags: [HTML.Tag] = []
    private var texts: [Words] = []
    private var title: Words?
    private var meta: [String: Words] = [:]
    private var found: [(at: Int, level: BeforeLaunch.Level, what: String)] = []

    init(html: [UInt8], folder: String?, root: String?) {
        self.html = html
        self.folder = folder
        self.root = root
    }

    mutating func findings() -> [BeforeLaunch.Finding] {
        split()
        // A layout or a partial has no head of its own: what it lacks may stand somewhere else.
        // A page that sends you on at once is seen by nobody.
        let sendsOn = tags.contains { $0.name == "meta" && $0.attributes["http-equiv"]?.lowercased() == "refresh" }
        if let html = first("html"), let head = first("head"), !sendsOn { wholePage(html: html, head: head.at) }
        for name in ["robots", "googlebot"] {
            if let m = meta[name], m.text.lowercased().contains("noindex") {
                mend(m.at, "noindex: search engines leave this page out")
            }
        }
        for tag in tags { addresses(tag) }
        for text in texts { words(text) }
        return placed()
    }

    private mutating func mend(_ at: Int, _ what: String) { found.append((at, .mend, what)) }
    private mutating func look(_ at: Int, _ what: String) { found.append((at, .look, what)) }
    private func first(_ name: String) -> HTML.Tag? { tags.first { $0.name == name } }

    /// Sorts the page into the tags and the words that a visitor gets
    private mutating func split() {
        // What stands in these isn't read by a visitor
        let silentTags: Set = ["script", "style", "noscript", "template", "svg"]
        var silent = ""
        var depth = 0
        var inTitle = false
        for part in HTML.read(html) {
            if depth > 0 {
                switch part {
                case .tag(let tag) where tag.name == silent && !tag.closesItself: depth += 1
                case .end(name: silent): depth -= 1
                default: break
                }
                continue
            }
            switch part {
            case .tag(let tag):
                if silentTags.contains(tag.name), HTML.raw.contains(tag.name) || !tag.closesItself {
                    silent = tag.name
                    depth = 1
                }
                if tag.name == "title", title == nil {
                    title = ("", tag.at)
                    inTitle = true
                }
                if tag.name == "meta" {
                    let name = (tag.attributes["property"] ?? tag.attributes["name"] ?? "").lowercased()
                    if !name.isEmpty, meta[name] == nil { meta[name] = (trimmed(tag.attributes["content"]), tag.at) }
                }
                tags.append(tag)
            case .end(let name):
                if name == "title" { inTitle = false }
            case .text(let text, let at):
                if inTitle { title?.text += text }
                texts.append((text, at))
            }
        }
    }

    private mutating func wholePage(html: HTML.Tag, head: Int) {
        let none: Words = ("", head)
        let title = title ?? none
        let name = title.text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if name.isEmpty {
            mend(title.at, "no title: the browser tab and the search result show the address")
        } else if Pattern.defaultTitle.fits(name) {
            mend(title.at, "the title is still a default: \(name)")
        }

        let description = meta["description"] ?? none
        if description.text.isEmpty { mend(description.at, "no meta description: a search engine picks a sentence itself") }
        let viewport = meta["viewport"] ?? none
        if viewport.text.isEmpty { mend(viewport.at, "no viewport: a phone shows the wide page made small") }

        let picture = meta["og:image"] ?? meta["og:image:url"] ?? meta["twitter:image"] ?? none
        if picture.text.isEmpty {
            mend(picture.at, "no og:image: a shared link shows no picture")
        } else if !Pattern.filledIn.fits(picture.text), !Pattern.whole.fits(picture.text) {
            mend(picture.at, "og:image has to be a whole address, with https: \(picture.text)")
        }

        if html.attributes["lang", default: ""].isEmpty {
            look(html.at, "no lang on <html>: a screen reader guesses the language")
        }
        let headings = tags.filter { $0.name == "h1" }
        if headings.isEmpty {
            look(head, "no h1 on this page")
        } else if headings.count > 1 {
            look(headings[1].at, "\(headings.count) h1 on this page")
        }
    }

    private mutating func addresses(_ tag: HTML.Tag) {
        for key in ["href", "src", "action", "content"] {
            let value = trimmed(tag.attributes[key])
            if value.isEmpty || Pattern.filledIn.fits(value) { continue }
            let leadsToFile = key == "src" || (key == "href" && ["a", "link", "area"].contains(tag.name))
            if Pattern.ownComputer.fits(value) {
                mend(tag.at, "this address works on your own computer only: \(value)")
            } else if key != "content", Pattern.preview.fits(value) {
                look(tag.at, "an address of a preview or test site: \(value)")
            } else if leadsToFile, isMissing(value) {
                mend(tag.at, "nothing stands at \(value)")
            }
        }
        // With one of these a link without an address does something after all
        let scripted = ["onclick", "role", "@click", "x-on:click", "data-toggle", "data-bs-toggle"]
        if tag.name == "a", let href = tag.attributes["href"], ["", "#"].contains(trimmed(href)),
           !scripted.contains(where: { tag.attributes[$0] != nil }) {
            look(tag.at, "a link that leads nowhere")
        } else if tag.name == "img", tag.attributes["alt"] == nil {
            look(tag.at, "a picture without alt: write what it shows, or alt=\"\" when it is decoration")
        }
    }

    /// Whether an address leads to a file that isn't there. An address of another site, or one from
    /// the root when the root isn't known, is never called missing.
    private func isMissing(_ address: String) -> Bool {
        guard let folder, !Pattern.scheme.fits(address) else { return false }
        let written = String(address.prefix { $0 != "?" && $0 != "#" })
        let path = written.removingPercentEncoding ?? written
        if path.isEmpty { return false }
        if path.hasPrefix("/"), root == nil { return false }
        let target = path.hasPrefix("/") ? root! + path : folder + "/" + path
        let files = FileManager.default
        var isFolder: ObjCBool = false
        if files.fileExists(atPath: target, isDirectory: &isFolder) {
            return isFolder.boolValue && !["index.html", "index.htm"].contains { files.fileExists(atPath: target + "/" + $0) }
        }
        return !files.fileExists(atPath: target + ".html") // many hosts show about.html at /about
    }

    private mutating func words(_ text: Words) {
        for (pattern, level, name) in [
            (Pattern.lorem, BeforeLaunch.Level.mend, "left over"), (.leftOver, .look, "left over"),
            (.example, .look, "words of an example"),
        ] {
            for range in pattern.ranges(in: text.text) {
                found.append((text.at + text.text[..<range.lowerBound].utf8.count, level, "\(name): \(text.text[range])"))
            }
        }
    }

    /// In the order of the page, each with its line and letter
    private func placed() -> [BeforeLaunch.Finding] {
        let newline = UInt8(ascii: "\n")
        var line = 1, start = 0, done = 0
        return found.enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map { _, one in
            let between = html[done..<one.at]
            line += between.lazy.filter { $0 == newline }.count
            if let last = between.lastIndex(of: newline) { start = last + 1 }
            done = one.at
            let column = String(decoding: html[start..<one.at], as: UTF8.self).unicodeScalars.count + 1
            return BeforeLaunch.Finding(level: one.level, what: one.what, line: line, column: column)
        }
    }

    private func trimmed(_ text: String?) -> String { (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// The words and addresses that a maker's tool left there.
struct Pattern {
    private let expression: NSRegularExpression

    private init(_ pattern: String, _ options: NSRegularExpression.Options = .caseInsensitive) {
        expression = try! NSRegularExpression(pattern: pattern, options: options)
    }

    func fits(_ text: String) -> Bool {
        expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    func ranges(in text: String) -> [Range<String.Index>] {
        expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
    }

    static let defaultTitle = Pattern(#"^(?:vite(?: app| \+ [\w+ ]+)?|create next app|react app|home(?: ?page)?|untitled(?: document)?|document|index)$"#)
    static let lorem = Pattern("lorem ipsum")
    /// "todo" is Spanish for "all", so only the capitals count
    static let leftOver = Pattern(#"\b(?:TODO|FIXME)\b"#, [])
    static let example = Pattern("your (?:company|product|tagline) here|john doe|jane doe|acme inc")
    static let ownComputer = Pattern(#"^(?:https?:)?//(?:localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\]|[\w.-]+\.(?:test|local|localhost))(?:[:/?#]|$)|^file:"#)
    static let preview = Pattern(#"^(?:https?:)?//[^/?#]*(?:\.vercel\.app|\.netlify\.app|\.pages\.dev|\.ngrok(?:-free)?\.app|\.ngrok\.io|\.trycloudflare\.com)"#)
    /// A template fills these in, nobody can say with what
    static let filledIn = Pattern(#"\{\{|\{%|<%|\$\{|<\?|\{#"#)
    static let whole = Pattern("^https?://")
    static let scheme = Pattern("^(?:[a-z][a-z0-9+.-]*:|//)")
}
