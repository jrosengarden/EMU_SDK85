import SwiftUI
import UniformTypeIdentifiers
import z80

// Loading programs and monitor ROMs, offered by the File menu (Mac and iPad
// menu bar) and the on-screen folder button (all devices). Circuit carries
// out each request: file picker, load, board reset.
enum BoardRequest: Equatable {
    case loadProgram
    case loadMonitor
    case restoreMonitor
}

// Shared between the menu commands (declared on the App scene) and Circuit.
final class BoardCenter: ObservableObject {
    static let shared = BoardCenter()
    @Published var request: BoardRequest?
}

// What the file picker is loading for.
enum LoadTarget: String, Identifiable {
    case program
    case monitor

    var id: String { rawValue }

    // Either kind may be Intel HEX (addresses inside) or raw binary. A
    // program binary asks for its address; a ROM binary starts at 0000.
    var contentTypes: [UTType] { [.intelHex, .bin] }
}

struct BoardMenuItems: View {
    var body: some View {
        Button("Load Program…") { BoardCenter.shared.request = .loadProgram }
        Button("Load Monitor ROM…") { BoardCenter.shared.request = .loadMonitor }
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
            .alert("Cannot Load", isPresented: errorShown) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(loadError ?? "")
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
        case .loadMonitor:
            loadTarget = .monitor
        case .restoreMonitor:
            load {
                circuitIO.restoreStandardMonitor()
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
        load { circuitIO.load(bytes: file.data, atMemoryAddress: address) }
    }

    // Intel HEX carries its own addresses, so it loads with no prompt.
    private func loadIntelHex(_ file: LoadedFile) {
        do {
            let blocks = try IntelHex.parse(file.data)
            load {
                for block in blocks {
                    circuitIO.load(bytes: block.bytes, atMemoryAddress: block.address)
                }
            }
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
        case .monitor:
            guard let bytes = monitorImage(from: file) else { return }
            guard bytes.count <= CircuitIO.romSize else {
                loadError = "A monitor ROM can be at most \(CircuitIO.romSize) bytes; this file is \(bytes.count)."
                return
            }
            load { circuitIO.installCustomMonitor(bytes) }
        }
    }

    // The ROM image a monitor file describes. A .hex file is laid into an
    // erased (FF) ROM; every block must fall inside the ROM's address range.
    private func monitorImage(from file: LoadedFile) -> Data? {
        guard file.isIntelHex else { return file.data }
        do {
            let blocks = try IntelHex.parse(file.data)
            var image = Data(repeating: 0xFF, count: CircuitIO.romSize)
            for block in blocks {
                let start = Int(block.address)
                let end = start + block.bytes.count
                guard end <= CircuitIO.romSize else {
                    loadError = String(format: "%@ has data at %04X, outside the monitor ROM (0000 to %04X).",
                                       file.url.lastPathComponent, max(start, CircuitIO.romSize),
                                       CircuitIO.romSize - 1)
                    return nil
                }
                image.replaceSubrange(start..<end, with: block.bytes)
            }
            return image
        } catch let error as IntelHex.ParseError {
            loadError = "\(file.url.lastPathComponent): \(error.message)"
        } catch {
            loadError = error.localizedDescription
        }
        return nil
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
