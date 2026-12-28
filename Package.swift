// swift-tools-version:5.9
// Optional: build_app.sh compiles with swiftc directly and does not need this file.
import PackageDescription

let package = Package(
    name: "Sherlock",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Sherlock",
            path: "Sources/Sherlock"
        )
    ]
)
