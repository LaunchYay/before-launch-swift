import BeforeLaunch
import Foundation
import XCTest

final class BeforeLaunchTests: XCTestCase {
    let site = Bundle.module.resourceURL!.appendingPathComponent("site")

    func whats(_ html: String) -> [String] { BeforeLaunch.check(html: html).map(\.what) }

    func testEveryMistakeIsNamedAtItsPlace() throws {
        let found = try BeforeLaunch.check(file: site.appendingPathComponent("index.html"), root: site).map(\.description)
        XCTAssertEqual(found, [
            "2:1  look  no lang on <html>: a screen reader guesses the language",
            "3:1  MEND  no meta description: a search engine picks a sentence itself",
            "3:1  MEND  no viewport: a phone shows the wide page made small",
            "4:3  MEND  the title is still a default: Vite App",
            "5:3  MEND  noindex: search engines leave this page out",
            "6:3  MEND  og:image has to be a whole address, with https: /share.png",
            "7:3  MEND  this address works on your own computer only: http://localhost:3000/",
            "11:3  look  2 h1 on this page",
            "13:6  MEND  left over: Lorem ipsum",
            "14:84  MEND  nothing stands at gone.html#x",
            "14:115  MEND  nothing stands at /img/",
            "15:3  look  a link that leads nowhere",
            "16:32  MEND  nothing stands at img/b.png",
            "16:32  look  a picture without alt: write what it shows, or alt=\"\" when it is decoration",
            "19:3  look  an address of a preview or test site: https://my-app.vercel.app/x",
        ])
    }

    func testAFolderGivesItsPagesInOrder() throws {
        let found = try BeforeLaunch.check(folder: site).map { "\($0.path.dropFirst(site.path.count + 1)) \($0.findings.count)" }
        XCTAssertEqual(found, ["_nav.html 1", "about.html 0", "good.html 0", "index.html 15", "blog/index.html 0"])
    }

    func testBrokenHTML() {
        for text in [
            "", "<", "</", "<a", "<a href", "<a href=", "<a href=\"", "<html><head><title>", "<p <b>>", "<!--", "<!-->", "<!",
            "<a / b>", "</script></svg>", "\u{FEFF}<!-- -->", "a < b && c > d", "<é>", "<a href=é>é</a>", "<script>", "%",
            "<svg><svg></svg>", "<title></title>", "<script></script>", "<a =>x</a>", "<a href='%'>", "<a href='%00'>",
        ] { _ = whats(text) }
        XCTAssertEqual(whats("<svg/><p>TODO</p>"), ["left over: TODO"])
        XCTAssertEqual(whats("1 < 2 <p>TODO</p>"), ["left over: TODO"])
        XCTAssertEqual(whats("<svg><svg></svg>TODO</svg><!-- TODO --><script>'</b> TODO'</script>"), [])
        XCTAssertEqual(whats("<a href=\"gone.html\">x</a><img src=\"/b.png\" alt=\"\">"), [])
    }

    func testLettersAreCountedAndNotBytes() {
        let found = BeforeLaunch.check(html: "<p>é</p>\n<p>éé TODO</p>")
        XCTAssertEqual(found.map { [$0.line, $0.column] }, [[2, 7]])
        XCTAssertEqual(whats("<p>todo lo que</p>"), [])
        XCTAssertEqual(BeforeLaunch.check(html: "<p>LOREM IPSUM</p>").map(\.level), [.mend])
    }

    func testWindowsLineEnds() {
        XCTAssertEqual(BeforeLaunch.check(html: "<p>\r\n</p>\r\n  TODO").map { [$0.line, $0.column] }, [[3, 3]])
        XCTAssertEqual(whats("<a\r\nhref='#'\r\n>x</a>"), ["a link that leads nowhere"])
    }

    func testWhatATemplateFillsInIsLeftAlone() {
        XCTAssertEqual(
            whats("<a href=\"{{ url }}\">x</a><img src=\"<%= x %>\" alt=\"\"><p>Hi {{ name }}, Your company here</p>"),
            ["words of an example: Your company here"])
        XCTAssertEqual(whats("<html><head><meta http-equiv=\"Refresh\" content=\"0; url=/new\"></head></html>"), [])
    }

    func testAttributesInEveryWayTheyAreWritten() {
        XCTAssertEqual(
            whats("<A HREF=http://localhost/>x</A><a href = '#' >y</a><a href>z</a><img alt src=x>"),
            ["this address works on your own computer only: http://localhost/", "a link that leads nowhere", "a link that leads nowhere"])
    }

    func testAFolderThatIsNotThere() {
        XCTAssertThrowsError(try BeforeLaunch.check(folder: site.appendingPathComponent("gone")))
    }
}
