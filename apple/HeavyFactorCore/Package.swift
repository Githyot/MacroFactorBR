// swift-tools-version: 6.0
// Lógica pura do HeavyFactor (cálculos de metas, alimentos, rótulos, peso).
// Não depende de UIKit nem de HealthKit: roda e é testada também no Linux (`swift test`).

import PackageDescription

let package = Package(
    name: "HeavyFactorCore",
    defaultLocalization: "pt-BR",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HeavyFactorCore", targets: ["HeavyFactorCore"]),
    ],
    targets: [
        .target(
            name: "HeavyFactorCore",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "HeavyFactorCoreTests",
            dependencies: ["HeavyFactorCore"],
            exclude: ["Fixtures"]
        ),
    ]
)
