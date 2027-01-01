// swift-tools-version: 6.2
// Only for fast logic tests on the Mac (`swift test`). The app itself is Habiscus.xcodeproj.
import PackageDescription

let package = Package(
    name: "HabiscusCore",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "HabiscusCore", path: "Habiscus/Core"),
        .testTarget(name: "HabiscusCoreTests", dependencies: ["HabiscusCore"], path: "Tests/HabiscusCoreTests", exclude: ["Fixtures"]),
    ],
    swiftLanguageModes: [.v5]
)
