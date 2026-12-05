// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SnapPerfect",
    platforms: [.macOS(.v14)],
    targets: [
        // 纯逻辑：Dock 解析、键位表、修饰键定义，可单测
        .target(name: "SnapCore"),
        // 菜单栏应用本体
        .executableTarget(name: "SnapPerfect", dependencies: ["SnapCore"]),
        .testTarget(name: "SnapCoreTests", dependencies: ["SnapCore"]),
    ],
    swiftLanguageModes: [.v5]
)
