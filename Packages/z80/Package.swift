// swift-tools-version: 5.6
// Local copy of github.com/otabuzzman/z80 0.1.16 (MIT), the CPU core of
// the emulator, kept here so fixes can be made. See README.md.

import PackageDescription

let package = Package(
    name: "z80",
    products: [
        .library(name: "z80", targets: ["z80"]),
    ],
    targets: [
        .target(
            name: "z80",
            dependencies: [],
            sources: [
                "IPorts.swift",
                "Memory.swift",
                "Z80.swift",
                "Z80Asm.swift",
                "Z80Mne.swift",
            ],
            swiftSettings: [
                .define("DEBUG", .when(configuration: .debug)),
                // The core runs millions of instructions a second; an
                // unoptimised Debug build would cap the emulated clock.
                .unsafeFlags(["-O"], .when(configuration: .debug)),
            ]),
    ]
)
