import SwiftUI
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
enum LoadTarget: Identifiable {
    case program(UShort)
    case monitor

    var id: String {
        switch self {
        case .program(let address): "program-\(address)"
        case .monitor: "monitor"
        }
    }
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
    @State private var loadError: String?

    func body(content: Content) -> some View {
        content
            .sheet(item: $loadTarget) { target in
                BinFileLoader { result in
                    picked(result, for: target)
                }
            }
            .onChange(of: boardCenter.request) {
                handle(boardCenter.request)
            }
            .alert("Load Program", isPresented: $askAddress) {
                TextField("Address", text: $addressText)
                Button("Choose File…", action: chooseProgramFile)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Load address in hex.")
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
            addressText = String(format: "%04X", displayAddress)
            askAddress = true
        case .loadMonitor:
            loadTarget = .monitor
        case .restoreMonitor:
            load {
                circuitIO.loadMonitor(try! Data(fromBinFile: "sdk85-0000")!)
            }
        }
    }

    private func chooseProgramFile() {
        let text = addressText.trimmingCharacters(in: .whitespaces)
        if let address = UShort(text, radix: 16) {
            loadTarget = .program(address)
        } else {
            loadError = "\(text) is not a hex address (0000 to FFFF)."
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

    private func picked(_ result: Result<Data, BinFileLoaderError>, for target: LoadTarget) {
        guard case .success(let bytes) = result else { return }
        switch target {
        case .program(let address):
            guard Int(address) + bytes.count <= 0x10000 else {
                loadError = String(format: "%d bytes do not fit in memory at %04X.", bytes.count, address)
                return
            }
            load { circuitIO.load(bytes: bytes, atMemoryAddress: address) }
        case .monitor:
            guard bytes.count <= CircuitIO.romSize else {
                loadError = "A monitor ROM can be at most \(CircuitIO.romSize) bytes; this file is \(bytes.count)."
                return
            }
            load { circuitIO.loadMonitor(bytes) }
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
