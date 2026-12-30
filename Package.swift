// swift-tools-version: 6.0
import PackageDescription

// HabitsCore holds every decision (pure, tested). OldHabits is the Mac side: windows, clicks, Finder, the
// menu. Cmd is the small app Spotlight finds. LiveCheck runs the real thing against StandIn, a throwaway app, so nobody's real apps are touched.
let package = Package(
    name: "OldHabits",
    platforms: [.macOS("15.0")],
    products: [.executable(name: "OldHabits", targets: ["OldHabits"])],
    targets: [
        .target(name: "HabitsCore", path: "Sources/HabitsCore"),
        .executableTarget(
            name: "OldHabits",
            dependencies: ["HabitsCore"],
            path: "Sources/OldHabits",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "Cmd",
            path: "Sources/Cmd",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "StandIn",
            path: "Tests/StandIn",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "LiveCheck",
            path: "Tests/LiveCheck",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "HabitsCoreTests", dependencies: ["HabitsCore"], path: "Tests/HabitsCoreTests"),
    ]
)
