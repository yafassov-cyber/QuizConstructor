// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "QuizKit",
    defaultLocalization: "ru",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
        .tvOS(.v26),
    ],
    products: [
        .library(name: "QuizKit", targets: ["QuizKit"]),
    ],
    targets: [
        .target(
            name: "QuizKit",
            resources: [
                .copy("Resources/Fonts"),
                .copy("Resources/Web"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
        .testTarget(
            name: "QuizKitTests",
            dependencies: ["QuizKit"],
            path: "Tests",
            sources: ["QuizKitTests"],
            resources: [
                .copy("Fixtures"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
    ]
)
