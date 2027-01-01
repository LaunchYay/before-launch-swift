// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "before-launch-swift",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "BeforeLaunch", targets: ["BeforeLaunch"]),
        .executable(name: "before-launch", targets: ["before-launch"]),
        .plugin(name: "CheckSite", targets: ["CheckSite"]),
    ],
    targets: [
        .target(name: "BeforeLaunch"),
        .executableTarget(name: "before-launch", dependencies: ["BeforeLaunch"]),
        .plugin(
            name: "CheckSite",
            capability: .command(intent: .custom(
                verb: "check-site",
                description: "Names what visitors would trip over in the folder of a built site")),
            dependencies: ["before-launch"]),
        .testTarget(name: "BeforeLaunchTests", dependencies: ["BeforeLaunch"], resources: [.copy("site")]),
    ]
)
