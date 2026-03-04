// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "TodoPanel",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TodoPanel", targets: ["TodoPanel"])
    ],
    targets: [
        .target(
            name: "TodoPanel",
            resources: [
                .copy("Resources/todo-skill.md"),
                .copy("Resources/todo-context-skill.md"),
                .copy("Resources/todo-all-skill.md"),
                .copy("Resources/todo-ref-skill.md"),
            ]
        )
    ]
)
