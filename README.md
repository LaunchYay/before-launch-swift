# before-launch for Swift

Reads the pages of a built site and names what a visitor, a chat app or a search engine would trip over, each with its line. For sites made with Ignite, Publish or any other generator, from the command line, as a plugin of the Swift package manager, or in a test.

```
$ swift package check-site Build
Build/index.html
  4:3  MEND  the title is still a default: Vite App
  5:3  MEND  noindex: search engines leave this page out
  7:3  MEND  this address works on your own computer only: http://localhost:3000/
  14:84  MEND  nothing stands at gone.html#x
  15:3  look  a link that leads nowhere
  ...

5 pages read, 11 to mend, 5 to look at.
```

`MEND` hurts a launch, `look` needs your judgment. It only reads, and nothing goes over the network.

## Add it to the package of your site

```swift
.package(url: "https://github.com/LaunchYay/before-launch-swift.git", from: "0.1.0")
```

Then `swift package check-site Build`, with the folder that your generator writes. Without a package of your own: `swift run before-launch PATH` in a copy of this repository.

## As a library

```swift
import BeforeLaunch

for page in try BeforeLaunch.check(folder: URL(fileURLWithPath: "Build")) {
    for finding in page.findings where finding.level == .mend {
        print(page.path, finding)
    }
}

// or the text of one page, which touches no file
BeforeLaunch.check(html: "<p>Lorem ipsum</p>")
```

## What it names

- a title that is missing or still `Vite App`, no description, no `og:image` or one that isn't a whole address, no viewport
- `noindex` that was meant for the test site
- addresses that work on your own computer only, and those of a preview site
- links and pictures whose file isn't there; links that begin with `/` count from the folder you give
- lorem ipsum, `TODO`, `Your company here`
- links that lead nowhere, pictures without `alt`, no `lang`, no `h1` or several

What a template still has to fill in, such as `{{ url }}`, is left alone. Words inside a script or an SVG are skipped. What stands in more than three pages comes from their layout, so the command tells it once.

## In a workflow

The command ends with 1 when there is something to mend, with `--strict` also when there is something to look at. `--github` writes the findings as annotations of GitHub Actions.

It needs macOS 13 or Linux, and Swift 5.9.

Made by the [LaunchYay](https://launchyay.com) team, with the help of an AI agent. The same check for a page that is online: [launchyay.com/check](https://launchyay.com/check).

MIT
