import BeforeLaunch
import Foundation

/// In how many pages the same thing may stand before it is told once for all of them
let often = 3

let help = """
    Names what visitors, chat apps and search engines would trip over in the pages of a built site.
    It reads files and changes nothing, and nothing goes over the network.

    Usage: before-launch [OPTIONS] PATH..

    PATH is the folder that becomes the site, such as Build or Output, or one .html file.

    Options:
      --strict   what somebody has to judge counts as a fault too
      --github   write annotations for GitHub Actions
      --help     this text

    Ends with 0 when there is nothing to mend, 1 when there is, 2 when a path can't be read.
    """

func complain(_ text: String) -> Never {
    FileHandle.standardError.write(Data((text + "\n").utf8))
    exit(2)
}

var strict = false, github = false
var paths: [String] = []
for argument in CommandLine.arguments.dropFirst() {
    switch argument {
    case "--strict": strict = true
    case "--github": github = true
    case "--help", "-h":
        print(help)
        exit(0)
    case let other where other.hasPrefix("--"): complain("There is no option \(other).\n\n\(help)")
    default: paths.append(argument)
    }
}
if paths.isEmpty { complain(help) }

var pages: [BeforeLaunch.Page] = []
for path in paths {
    let url = URL(fileURLWithPath: path)
    var isFolder: ObjCBool = false
    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else { complain("There is nothing at \(path).") }
    do {
        pages += isFolder.boolValue
            ? try BeforeLaunch.check(folder: url)
            : [BeforeLaunch.Page(path: url.path, findings: try BeforeLaunch.check(file: url))]
    } catch {
        complain("\(path) can't be read: \(error.localizedDescription)")
    }
}

// Paths as somebody here would type them
let here = FileManager.default.currentDirectoryPath + "/"
for i in pages.indices where pages[i].path.hasPrefix(here) { pages[i].path.removeFirst(here.count) }

/// Page by page. What stands in more than `often` pages comes from their layout, so it is told once.
func tell(_ pages: [BeforeLaunch.Page]) {
    struct Key: Hashable { var level: BeforeLaunch.Level, what: String }
    var on: [Key: [String]] = [:]
    for page in pages {
        for key in Set(page.findings.map { Key(level: $0.level, what: $0.what) }) { on[key, default: []].append(page.path) }
    }
    for page in pages {
        let own = page.findings.filter { on[Key(level: $0.level, what: $0.what)]!.count <= often }
        if own.isEmpty { continue }
        print(page.path)
        for finding in own { print("  \(finding)") }
        print()
    }
    let common = on.filter { $0.value.count > often }.sorted {
        ($0.key.level == .mend ? 0 : 1, $0.key.what) < ($1.key.level == .mend ? 0 : 1, $1.key.what)
    }
    for (key, places) in common {
        print("On \(places.count) pages: \(key.level == .mend ? "MEND" : "look")  \(key.what)\n  such as \(places[0])\n")
    }
}

/// https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands
func annotate(_ pages: [BeforeLaunch.Page]) {
    func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "%", with: "%25").replacingOccurrences(of: "\r", with: "%0D")
            .replacingOccurrences(of: "\n", with: "%0A")
    }
    for page in pages {
        let file = escaped(page.path).replacingOccurrences(of: ":", with: "%3A").replacingOccurrences(of: ",", with: "%2C")
        for f in page.findings {
            print("::\(f.level == .mend ? "error" : "notice") file=\(file),line=\(f.line),col=\(f.column)::\(escaped(f.what))")
        }
    }
}

if github { annotate(pages) } else { tell(pages) }
let all = pages.flatMap(\.findings)
let mend = all.filter { $0.level == .mend }.count
print("\(pages.count) page\(pages.count == 1 ? "" : "s") read, \(mend) to mend, \(all.count - mend) to look at.")
if pages.isEmpty { complain("There is no .html file here. Build the site first?") }
exit(mend > 0 || (strict && all.count > mend) ? 1 : 0)
