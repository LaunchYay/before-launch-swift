import Foundation

/// Names what a visitor, a chat app or a search engine would trip over in the pages of a site, each
/// with its line. It reads files and changes nothing, and nothing goes over the network.
///
/// ```swift
/// for page in try BeforeLaunch.check(folder: URL(fileURLWithPath: "Build")) {
///     for finding in page.findings {
///         print(page.path, finding)
///     }
/// }
/// ```
///
/// The same check for a page that is online stands at [launchyay.com/check](https://launchyay.com/check).
public enum BeforeLaunch {
    /// How much a finding weighs.
    public enum Level: String, Sendable {
        /// It hurts a launch.
        case mend
        /// Somebody has to judge.
        case look
    }

    /// One thing in a page. Line and column count from 1.
    public struct Finding: Hashable, Sendable, CustomStringConvertible {
        public var level: Level
        public var what: String
        public var line: Int
        public var column: Int

        public init(level: Level, what: String, line: Int, column: Int) {
            self.level = level
            self.what = what
            self.line = line
            self.column = column
        }

        public var description: String {
            "\(line):\(column)  \(level == .mend ? "MEND" : "look")  \(what)"
        }
    }

    /// A page of a folder with what was found in it.
    public struct Page: Hashable, Sendable {
        public var path: String
        public var findings: [Finding]

        public init(path: String, findings: [Finding]) {
            self.path = path
            self.findings = findings
        }
    }

    /// What is found in the text of one page. Links to files aren't looked up.
    public static func check(html: String) -> [Finding] {
        var look = Look(html: Array(html.utf8), folder: nil, root: nil)
        return look.findings()
    }

    /// Reads one file.
    ///
    /// - Parameter root: The folder that becomes the site. Links that begin with `/` count from
    ///   there, and without it they aren't looked up.
    public static func check(file: URL, root: URL? = nil) throws -> [Finding] {
        var look = Look(
            html: Array(try Data(contentsOf: file)), folder: file.deletingLastPathComponent().path, root: root?.path)
        return look.findings()
    }

    /// Reads every `.html` and `.htm` file in a folder, in the order of their names.
    ///
    /// Hidden folders, `node_modules`, `bower_components` and `vendor` are left out, and links to
    /// folders aren't followed.
    public static func check(folder: URL) throws -> [Page] {
        try pages(under: folder.path).map {
            Page(path: $0, findings: try check(file: URL(fileURLWithPath: $0), root: folder))
        }
    }

    private static func pages(under folder: String) throws -> [String] {
        let files = FileManager.default
        var pages: [String] = []
        var folders: [String] = []
        for name in try files.contentsOfDirectory(atPath: folder).sorted() {
            let path = folder.hasSuffix("/") ? folder + name : folder + "/" + name
            let kind = try files.attributesOfItem(atPath: path)[.type] as? FileAttributeType
            if kind == .typeDirectory {
                if !name.hasPrefix("."), !["node_modules", "bower_components", "vendor"].contains(name) {
                    folders.append(path)
                }
            } else if [".html", ".htm"].contains(where: name.lowercased().hasSuffix) {
                pages.append(path)
            }
        }
        return try pages + folders.flatMap(self.pages(under:))
    }
}
