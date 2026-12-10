import SwiftUI
import z80

// Keys and defaults for the in-app Settings screen. The key names match the
// original iOS Settings.bundle, so values stored there are still honoured.
enum SettingsKey {
    static let cpuClock = "cpuClock"
    static let watchdogInterval = "watchdogInterval"
    static let keyClick = "keyClick"
    static let ttyFont = "ttyFont"
    static let ttyColor = "ttyColor"
    static let showSelectableAreas = "showSelectableAreas"
    static let asmWriteHex = "asmWriteHex"
    static let asmWriteListing = "asmWriteListing"
    static let asmWriteBinary = "asmWriteBinary"
    static let projectsBookmark = "projectsBookmark"
    static let projectsTipShown = "projectsTipShown"
}

enum SettingsDefault {
    static let cpuClock: Double = 3_072_000 // real SDK-85: 6.144 MHz crystal / 2
    static let watchdogInterval: Double = -1 // never
    static let keyClick = true
    static let ttyFont = "Glass_TTY_VT220"
    static let ttyColor = "Green"
    static let asmWriteHex = true
    static let asmWriteListing = true
    static let asmWriteBinary = false
}

extension UserDefaults {
    static func registerAppDefaults() {
        UserDefaults.standard.register(defaults: [
            SettingsKey.cpuClock: SettingsDefault.cpuClock,
            SettingsKey.watchdogInterval: SettingsDefault.watchdogInterval,
            SettingsKey.keyClick: SettingsDefault.keyClick,
            SettingsKey.ttyFont: SettingsDefault.ttyFont,
            SettingsKey.ttyColor: SettingsDefault.ttyColor,
            SettingsKey.asmWriteHex: SettingsDefault.asmWriteHex,
            SettingsKey.asmWriteListing: SettingsDefault.asmWriteListing,
            SettingsKey.asmWriteBinary: SettingsDefault.asmWriteBinary,
        ])
    }
}

// app specific
// Trace hooks are only handed out in Debug builds with the matching setting
// on; otherwise they are nil. The Z80 core calls them on every memory fetch
// and opcode, so checking the setting inside the closure cost a defaults
// lookup several times per instruction and capped the emulated clock.
// Changing a trace setting takes effect at the next launch. There is no UI
// for these: enable one with a scheme launch argument, e.g. -traceOpcode YES.
extension UserDefaults {
    private static func tracing(_ key: String) -> Bool {
        _isDebugAssertConfiguration() && UserDefaults.standard.bool(forKey: key)
    }

    static var traceMemory: Z80.TraceMemory? {
        guard tracing("traceMemory") else { return nil }
        return { addr, data in
            print(String(format: "  %04X %02X ", addr, data))
        }
    }

    static var traceOpcode: Z80.TraceOpcode? {
        guard tracing("traceOpcode") else { return nil }
        return { prefix, opcode, imm, imm16, dimm in
            print(Z80Mne.mnemonic(prefix, opcode, imm, imm16, dimm))
        }
    }

    static var traceNmiInt: Z80.TraceNmiInt? {
        guard tracing("traceNmiInt") else { return nil }
        return { interrupt, addr, instruction in
            switch interrupt {
            case .Nmi:
                print(String(format: "NMI PC: 0x%04X", addr))
            case .Int0:
                print(String(format: "IM0 instruction: 0x%02X", instruction))
            case .Int1:
                print(String(format: "IM1 PC: 0x%04X", addr))
            case .Int2:
                print(String(format: "IM2 PC: 0x%04X", addr))
            }
        }
    }

    static var traceIO: TraceIO? {
        guard tracing("traceIO") else { return nil }
        return { rdPort, port, data in
            if rdPort {
                print(String(format: "  IN 0x%04X : 0x%02X", port, data))
            } else {
                print(String(format: "  OUT 0x%04X : 0x%02X (%@)", port, data, data.bitsToString))
            }
        }
    }
}

extension Byte {
    var bitsToString: String {
        let b = String(self, radix: 2)
        let a = Array<Character>(repeating: "0", count: 8 - b.count)
        return String("0b" + a + b)
    }

    var reverseBits: Byte {
        var a = (self & 0xF0) >> 4 | (self & 0x0F) << 4
        a = (a & 0xCC) >> 2 | (a & 0x33) << 2
        a = (a & 0xAA) >> 1 | (a & 0x55) << 1
        return a
    }
} 
