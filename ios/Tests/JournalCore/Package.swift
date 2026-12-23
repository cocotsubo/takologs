// swift-tools-version: 5.9
// Tests du modèle du journal (fusion, suppressions) sans Xcode ni simulateur : `cd Tests/JournalCore && swift test`.
// Sources/JournalCore/Models.swift est un lien vers TakoLogs/Core/Models.swift : c'est bien le code de l'app qui est testé.
import PackageDescription

let package = Package(
    name: "JournalCore",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "JournalCore"),
        .testTarget(name: "JournalCoreTests", dependencies: ["JournalCore"]),
    ]
)
