// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RecipeLog",
    platforms: [.macOS(.v15)],
    products: [.library(name: "RecipeCore", targets: ["RecipeCore"])],
    targets: [
        .executableTarget(name: "RecipeLog", dependencies: ["RecipeCore"], path: "App"),
        .target(name: "RecipeCore", resources: [.process("Resources")]),
        .testTarget(name: "RecipeCoreTests", dependencies: ["RecipeCore", "RecipeLog"]),
    ]
)
