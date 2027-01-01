import Foundation
import PackagePlugin

/// `swift package check-site Build` runs the command `before-launch` on a folder of this package.
@main
struct CheckSite: CommandPlugin {
    func performCommand(context: PluginContext, arguments: [String]) async throws {
        let tool = try context.tool(named: "before-launch")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool.path.string)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            Diagnostics.error("before-launch found something to mend (\(process.terminationStatus))")
        }
    }
}
