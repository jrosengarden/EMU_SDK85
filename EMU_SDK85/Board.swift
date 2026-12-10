import SwiftUI
import UniformTypeIdentifiers
import z80

// Loading programs and monitor ROMs, offered by the File menu (Mac and iPad
// menu bar) and the on-screen folder button (all devices). Circuit carries
// out each request: file picker, load, board reset. There is no separate
// monitor load: a file whose data lies in the ROM (0000-0FFF) asks whether
// to install it as the monitor or load it as a program.
enum BoardRequest: Equatable {
    case loadProgram
    case restoreMonitor
    // Load a known file as a program, exactly as if Load Program had
    // picked it (the Studio's Send to Emulator).
    case loadProgramFile(URL)
}

// Shared between the menu commands (declared on the App scene) and Circuit.
final class BoardCenter: ObservableObject {
    static let shared = BoardCenter()
    @Published var request: BoardRequest?
    // A page for Circuit to slide to, and the page it is showing.
    @Published var page: BoardPage?
    @Published var currentPage: BoardPage = .pcb
    // A short message shown over the board for a few seconds (the GO hint
    // after Send to Emulator).
    @Published var notice: String?
}

// What the file picker is loading for.
enum LoadTarget: String, Identifiable {
    case program

    var id: String { rawValue }

    // Intel HEX (addresses inside) or raw binary (asks for its address).
    var contentTypes: [UTType] { [.intelHex, .bin] }
}

// A load whose data lies in the monitor ROM, waiting for the user to pick
// Install as Monitor or Load as Program.
enum RomLoad {
    case hex(LoadedFile, [IntelHex.Block])
    case bin(LoadedFile, UShort)

    var name: String {
        switch self {
        case .hex(let file, _), .bin(let file, _): file.url.lastPathComponent
        }
    }
}

struct BoardMenuItems: View {
    var body: some View {
        Button("Load Program…") { BoardCenter.shared.request = .loadProgram }
        Divider()
        Button("Restore Standard Monitor") { BoardCenter.shared.request = .restoreMonitor }
    }
}

struct BoardCommands: Commands {
    var body: some Commands {
        // Replaces New Window: the emulated board is a single shared machine.
        CommandGroup(replacing: .newItem) {
            BoardMenuItems()
        }
    }
}

struct BoardButton: View {
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Menu {
            BoardMenuItems()
        } label: {
            Image(systemName: "folder.fill")
                .font(sizeClass == .compact ? .title2 : .title)
                .padding(sizeClass == .compact ? 4 : 6)
                .foregroundStyle(.black)
                .background(Circle().fill(.white))
                .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
        }
        // iOS reverses a menu that opens upward from the bottom of the
        // screen; keep the items in declared order everywhere.
        .menuOrder(.fixed)
        // Plain, like the other board buttons: the default menu style adds
        // its own padding around the label on iOS 26 and later.
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Load")
        .help("Load a program or monitor ROM")
    }
}

// The loading UI: address prompt, file picker, error alert, and the
// stop-load-reset sequence. Kept out of Circuit's body, whose modifier chain
// is already long enough to defeat the type checker.
struct BoardLoading: ViewModifier {
    @Binding var isLoading: Bool

    @EnvironmentObject private var circuitIO: CircuitIO
    @EnvironmentObject private var watchdog: Watchdog
    @AppStorage(SettingsKey.watchdogInterval) private var interval = SettingsDefault.watchdogInterval
    @ObservedObject private var boardCenter = BoardCenter.shared

    @State private var loadTarget: LoadTarget?
    @State private var askAddress = false
    @State private var addressText = ""
    @State private var pendingBinary: LoadedFile?
    @State private var romLoad: RomLoad?
    @State private var loadError: String?

    func body(content: Content) -> some View {
        content
            .sheet(item: $loadTarget) { target in
                BinFileLoader(contentTypes: target.contentTypes) { result in
                    picked(result, for: target)
                }
            }
            .onChange(of: boardCenter.request) {
                handle(boardCenter.request)
            }
            .alert("Load Program", isPresented: $askAddress) {
                TextField("Address", text: $addressText)
                Button("Load", action: loadPendingBinary)
                Button("Cancel", role: .cancel) { pendingBinary = nil }
            } message: {
                Text("Load address in hex for \(pendingBinary?.url.lastPathComponent ?? "the file").")
            }
            .alert("Load into the Monitor ROM?", isPresented: romChoiceShown) {
                Button("Install as Monitor") { installRomLoad() }
                Button("Load as Program") { loadRomLoadAsProgram() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("\(romLoad?.name ?? "This file") loads into the monitor ROM (0000-0FFF).\n\n"
                     + "Install as Monitor erases the ROM first and keeps this monitor "
                     + "at every launch, until File > Restore Standard Monitor. Any data "
                     + "beyond the ROM loads into RAM.\n\n"
                     + "Load as Program overwrites only these bytes, leaving the rest of "
                     + "the old monitor in place; the standard monitor returns at the "
                     + "next launch.")
            }
            .alert("Cannot Load", isPresented: errorShown) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(loadError ?? "")
            }
    }

    private var romChoiceShown: Binding<Bool> {
        Binding(get: { romLoad != nil },
                set: { if !$0 { romLoad = nil } })
    }

    // Installs the ROM part (0000-0FFF) as the monitor, in an erased
    // (FF) image. Anything beyond the ROM, such as a monitor source's RAM
    // variables, is loaded into RAM as a program load would.
    private func installRomLoad() {
        guard let pending = romLoad else { return }
        romLoad = nil
        let romSize = CircuitIO.romSize
        var image = Data(repeating: 0xFF, count: romSize)
        var ram: [(address: UShort, bytes: Data)] = []
        func place(_ bytes: Data, at address: Int) {
            let romCount = max(0, min(bytes.count, romSize - address))
            if romCount > 0 {
                image.replaceSubrange(address..<address + romCount,
                                      with: bytes.prefix(romCount))
            }
            if romCount < bytes.count {
                let start = address + romCount
                ram.append((UShort(start), Data(bytes.dropFirst(romCount))))
            }
        }
        switch pending {
        case .hex(_, let blocks):
            for block in blocks { place(block.bytes, at: Int(block.address)) }
        case .bin(let file, let address):
            place(file.data, at: Int(address))
        }
        load {
            circuitIO.installCustomMonitor(image)
            for part in ram {
                circuitIO.load(bytes: part.bytes, atMemoryAddress: part.address)
            }
        }
    }

    private func loadRomLoadAsProgram() {
        guard let pending = romLoad else { return }
        romLoad = nil
        switch pending {
        case .hex(_, let blocks):
            load {
                for block in blocks {
                    circuitIO.load(bytes: block.bytes, atMemoryAddress: block.address)
                }
            }
        case .bin(let file, let address):
            load { circuitIO.load(bytes: file.data, atMemoryAddress: address) }
        }
    }

    private var errorShown: Binding<Bool> {
        Binding(get: { loadError != nil },
                set: { if !$0 { loadError = nil } })
    }

    private func handle(_ request: BoardRequest?) {
        guard let request else { return }
        boardCenter.request = nil
        switch request {
        case .loadProgram:
            loadTarget = .program
        case .restoreMonitor:
            load {
                circuitIO.restoreStandardMonitor()
            }
        case .loadProgramFile(let url):
            do {
                let data = try Data(contentsOf: url)
                picked(.success(LoadedFile(data: data, url: url)), for: .program)
            } catch {
                loadError = "\(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
    }

    // A raw binary has no address of its own: load it where the user says.
    private func loadPendingBinary() {
        guard let file = pendingBinary else { return }
        pendingBinary = nil
        let text = addressText.trimmingCharacters(in: .whitespaces)
        guard let address = UShort(text, radix: 16) else {
            loadError = "\(text) is not a hex address (0000 to FFFF)."
            return
        }
        guard Int(address) + file.data.count <= 0x10000 else {
            loadError = String(format: "%d bytes do not fit in memory at %04X.", file.data.count, address)
            return
        }
        if Int(address) < CircuitIO.romSize {
            romLoad = .bin(file, address)
            return
        }
        load { circuitIO.load(bytes: file.data, atMemoryAddress: address) }
    }

    // Intel HEX carries its own addresses, so it loads with no prompt. A
    // banner then shows what was loaded and, when the file names its start
    // address, what to key in to run it.
    private func loadIntelHex(_ file: LoadedFile) {
        do {
            let contents = try IntelHex.read(file.data)
            let blocks = contents.blocks
            if let lowest = blocks.map({ Int($0.address) }).min(), lowest < CircuitIO.romSize {
                romLoad = .hex(file, blocks)
                return
            }
            load {
                for block in blocks {
                    circuitIO.load(bytes: block.bytes, atMemoryAddress: block.address)
                }
            }
            var notice = "Loaded \(file.url.lastPathComponent): \(contents.range)."
            if let start = contents.start {
                notice += String(format: " To run: GO, %04X, EXEC", start)
            }
            BoardCenter.shared.notice = notice
        } catch let error as IntelHex.ParseError {
            loadError = "\(file.url.lastPathComponent): \(error.message)"
        } catch {
            loadError = error.localizedDescription
        }
    }

    // Address shown in the display's address field, as the load default.
    private var displayAddress: UShort {
        let a1 = (SevenSegmentDisplay.pgfedcbaHex10Map[circuitIO.AF1] ?? 0) * 4096
        let a2 = (SevenSegmentDisplay.pgfedcbaHex10Map[circuitIO.AF2] ?? 0) * 256
        let a3 = (SevenSegmentDisplay.pgfedcbaHex10Map[circuitIO.AF3] ?? 0) * 16
        // mask decimal point in rightmost digit
        let a4 = (SevenSegmentDisplay.pgfedcbaHex10Map[circuitIO.AF4 & 0x7F] ?? 0)
        return a1 + a2 + a3 + a4
    }

    private func picked(_ result: Result<LoadedFile, BinFileLoaderError>, for target: LoadTarget) {
        guard case .success(let file) = result else { return }
        switch target {
        case .program:
            if file.isIntelHex {
                loadIntelHex(file)
            } else {
                pendingBinary = file
                addressText = String(format: "%04X", displayAddress)
                askAddress = true
            }
        }
    }

    // Stops the CPU, changes memory, then resets the board, with the
    // loading overlay shown meanwhile.
    private func load(_ change: @escaping () -> Void) {
        isLoading = true
        Task {
            await circuitIO.cancel()
            change()
            await circuitIO.reset()
            watchdog.alarm = false
            watchdog.restart(interval)
            try? await Task.sleep(nanoseconds: 750_000_000)
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.25)) {
                    isLoading = false
                }
            }
        }
    }
}
