import Foundation

/// A small reader of HTML: tags with their attributes, and text, each with the byte at which it
/// stands. It forgives broken HTML, as a browser does.
enum HTML {
    struct Tag {
        var name: String
        var attributes: [String: String] = [:]
        var at: Int
        var closesItself = false
    }

    enum Part {
        case tag(Tag)
        case end(name: String)
        case text(String, at: Int)
    }

    /// What stands in these isn't HTML, up to their own end tag.
    static let raw: Set<String> = ["script", "style", "title", "textarea"]

    static func read(_ html: [UInt8]) -> [Part] {
        var reader = Reader(html: html)
        return reader.parts()
    }

    private struct Reader {
        let html: [UInt8]
        var at = 0

        mutating func parts() -> [Part] {
            var parts: [Part] = []
            while at < html.count {
                if stands("<!--") {
                    at = find("-->", from: at + 4).map { $0 + 3 } ?? html.count
                } else if stands("<!") || stands("<?") {
                    at = find(">", from: at).map { $0 + 1 } ?? html.count
                } else if stands("</"), isLetter(at + 2) {
                    guard let end = find(">", from: at) else { break }
                    parts.append(.end(name: name(from: at + 2)))
                    at = end + 1
                } else if stands("<"), isLetter(at + 1) {
                    guard let tag = startTag() else { break }
                    parts.append(.tag(tag))
                    if HTML.raw.contains(tag.name) {
                        let end = endOfRaw(tag.name)
                        if end > at { parts.append(.text(string(at..<end), at: at)) }
                        at = end
                    }
                } else {
                    // A lone "<" is text, so the search for the next one begins behind it
                    let end = find("<", from: at + 1) ?? html.count
                    parts.append(.text(string(at..<end), at: at))
                    at = end
                }
            }
            return parts
        }

        /// nil when the tag never ends
        mutating func startTag() -> Tag? {
            var tag = Tag(name: name(from: at + 1), at: at)
            var i = at + 1
            while i < html.count, !isSpace(i), html[i] != slash, html[i] != close { i += 1 }
            while true {
                while i < html.count, isSpace(i) || html[i] == slash {
                    tag.closesItself = html[i] == slash
                    i += 1
                }
                guard i < html.count else { return nil }
                if html[i] == close {
                    at = i + 1
                    return tag
                }
                tag.closesItself = false
                let start = i
                i += 1
                while i < html.count, !isSpace(i), html[i] != equals, html[i] != close, html[i] != slash { i += 1 }
                let key = string(start..<i).lowercased()
                var next = i
                while next < html.count, isSpace(next) { next += 1 }
                var value = ""
                if next < html.count, html[next] == equals {
                    i = next + 1
                    while i < html.count, isSpace(i) { i += 1 }
                    guard i < html.count else { return nil }
                    if html[i] == UInt8(ascii: "\"") || html[i] == UInt8(ascii: "'") {
                        guard let end = html[(i + 1)...].firstIndex(of: html[i]) else { return nil }
                        value = string((i + 1)..<end)
                        i = end + 1
                    } else {
                        let from = i
                        while i < html.count, !isSpace(i), html[i] != close { i += 1 }
                        value = string(from..<i)
                    }
                }
                // The first of two attributes with one name counts
                if tag.attributes[key] == nil { tag.attributes[key] = HTML.unescaped(value) }
            }
        }

        /// The place of `</name`, or the end of the text
        func endOfRaw(_ name: String) -> Int {
            let wanted = Array(name.utf8)
            var from = at
            while let found = find("</", from: from) {
                let begin = found + 2
                if begin + wanted.count <= html.count,
                   zip(html[begin..<(begin + wanted.count)], wanted).allSatisfy({ $0 | 0x20 == $1 }) {
                    return found
                }
                from = begin
            }
            return html.count
        }

        func name(from start: Int) -> String {
            var i = start
            while i < html.count, !isSpace(i), html[i] != slash, html[i] != close { i += 1 }
            return string(start..<i).lowercased()
        }

        func stands(_ sign: StaticString) -> Bool {
            sign.withUTF8Buffer { at + $0.count <= html.count && html[at..<(at + $0.count)].elementsEqual($0) }
        }

        func find(_ sign: StaticString, from: Int) -> Int? {
            sign.withUTF8Buffer { sign in
                var i = from
                while i + sign.count <= html.count {
                    if html[i] == sign[0], html[i..<(i + sign.count)].elementsEqual(sign) { return i }
                    i += 1
                }
                return nil
            }
        }

        func string(_ range: Range<Int>) -> String { String(decoding: html[range], as: UTF8.self) }
        func isLetter(_ i: Int) -> Bool { i < html.count && (0x61...0x7A).contains(html[i] | 0x20) }
        func isSpace(_ i: Int) -> Bool { html[i] == 0x20 || (0x09...0x0D).contains(html[i]) }

        private let slash = UInt8(ascii: "/"), close = UInt8(ascii: ">"), equals = UInt8(ascii: "=")

        init(html: [UInt8]) { self.html = html }
    }

    /// Only what is written with a sign in an address or a name
    private static func unescaped(_ value: String) -> String {
        guard value.contains("&") else { return value }
        let signs = [
            ("&quot;", "\""), ("&#34;", "\""), ("&#39;", "'"), ("&#x27;", "'"), ("&#x2F;", "/"), ("&#47;", "/"),
            ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&"),
        ]
        return signs.reduce(value) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }
}
