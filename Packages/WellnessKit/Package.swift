// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "WellnessKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "WellnessModels", targets: ["WellnessModels"]),
        .library(name: "WellnessDomain", targets: ["WellnessDomain"]),
        .library(name: "WellnessPersistence", targets: ["WellnessPersistence"]),
        .library(name: "WellnessServices", targets: ["WellnessServices"]),
        .library(name: "WellnessCatalog", targets: ["WellnessCatalog"]),
        .library(name: "WellnessStores", targets: ["WellnessStores"]),
        .library(name: "WellnessUI", targets: ["WellnessUI"]),
        .library(name: "WellnessSync", targets: ["WellnessSync"]),
        .library(name: "WellnessTrainer", targets: ["WellnessTrainer"]),
    ],
    targets: [
        // Foundation only — no SwiftUI, no SwiftData, no UIKit.
        .target(
            name: "WellnessModels",
            dependencies: []
        ),

        // Pure logic. Foundation + WellnessModels.
        // The port target for ~14,000 LOC of business logic.
        // Cannot import persistence — no generator can secretly query.
        .target(
            name: "WellnessDomain",
            dependencies: ["WellnessModels"]
        ),

        // Starter foods, exercises, recipes as JSON resources.
        .target(
            name: "WellnessCatalog",
            dependencies: ["WellnessModels"],
            resources: [.process("Resources")]
        ),

        // SwiftData lives here and only here.
        .target(
            name: "WellnessPersistence",
            dependencies: ["WellnessModels", "WellnessCatalog"]
        ),

        // Notifications, export, preferences, content language.
        .target(
            name: "WellnessServices",
            dependencies: ["WellnessModels", "WellnessDomain", "WellnessCatalog", "WellnessPersistence"]
        ),

        // @Observable feature stores — the only module that may hold mutable app state.
        .target(
            name: "WellnessStores",
            dependencies: ["WellnessModels", "WellnessDomain", "WellnessPersistence", "WellnessServices"]
        ),

        // Sync engine. Pure logic + persistence — deliberately NO networking, so
        // every merge, ordering and conflict rule is fast-testable without a server.
        // The Supabase transport plugs in behind SyncTransport (T1b).
        .target(
            name: "WellnessSync",
            dependencies: ["WellnessModels", "WellnessPersistence"]
        ),

        // Trainer-side domain: capabilities, coach changes, roster analytics.
        // No SwiftUI, no networking — all of it fast-testable.
        .target(
            name: "WellnessTrainer",
            dependencies: ["WellnessModels", "WellnessDomain", "WellnessSync", "WellnessCatalog"]
        ),

        // Design system + shared components. SwiftUI, no domain logic, no persistence.
        .target(
            name: "WellnessUI",
            dependencies: ["WellnessModels", "WellnessDomain", "WellnessCatalog", "WellnessStores", "WellnessServices", "WellnessTrainer"],
            resources: [.process("Resources")]
        ),

        // --- Test support ---

        // Shared fixtures, fixed clock/dates, store harness and fault injectors for
        // every test target. A library, NOT a test target: it must not import Testing.
        .target(
            name: "WellnessTestSupport",
            dependencies: [
                "WellnessModels", "WellnessDomain", "WellnessCatalog",
                "WellnessPersistence", "WellnessServices", "WellnessStores",
            ],
            path: "Tests/WellnessTestSupport"
        ),

        // --- Tests ---

        .testTarget(
            name: "WellnessCatalogTests",
            dependencies: ["WellnessCatalog", "WellnessModels", "WellnessTestSupport"]
        ),
        .testTarget(
            name: "WellnessDomainTests",
            dependencies: ["WellnessDomain", "WellnessModels", "WellnessCatalog", "WellnessTestSupport"]
        ),
        .testTarget(
            name: "WellnessPersistenceTests",
            dependencies: ["WellnessPersistence", "WellnessModels", "WellnessCatalog", "WellnessTestSupport"]
        ),
        .testTarget(
            name: "WellnessServicesTests",
            dependencies: ["WellnessServices", "WellnessModels", "WellnessCatalog", "WellnessDomain", "WellnessPersistence", "WellnessTestSupport"]
        ),
        .testTarget(
            name: "WellnessStoresTests",
            dependencies: ["WellnessStores", "WellnessModels", "WellnessPersistence", "WellnessServices", "WellnessTestSupport"]
        ),
        .testTarget(
            name: "WellnessUITests",
            dependencies: [
                "WellnessUI", "WellnessModels", "WellnessStores", "WellnessServices",
                "WellnessTrainer", "WellnessPersistence", "WellnessTestSupport",
            ]
        ),
        .testTarget(
            name: "WellnessSyncTests",
            dependencies: ["WellnessSync", "WellnessModels", "WellnessPersistence", "WellnessTestSupport"]
        ),
        .testTarget(
            name: "WellnessTrainerTests",
            dependencies: ["WellnessTrainer", "WellnessModels", "WellnessDomain", "WellnessCatalog", "WellnessTestSupport"]
        ),
        // Layer 0: scans the other test targets' sources for the rules in docs/TESTING.md.
        // No dependencies: it reads files, it does not import anything under test.
        .testTarget(name: "TestHygieneTests", dependencies: []),
        .testTarget(
            name: "WellnessGoldenTests",
            dependencies: [
                "WellnessDomain", "WellnessModels", "WellnessCatalog", "WellnessServices",
                "WellnessPersistence", "WellnessTestSupport",
            ],
            // The corpus is read from the source tree through #filePath, not bundled.
            exclude: ["Corpus"]
        ),
    ]
)
