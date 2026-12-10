import SwiftUI
import UIKit
import z80

struct Tty: View {
    var isPortrait: Bool
    // The board view ignores the safe area so the photo fills the screen;
    // the terminal text must still clear the status bar, Dynamic Island and
    // rounded corners.
    var safeArea = EdgeInsets()
    
    @EnvironmentObject var watchdog: Watchdog
    @EnvironmentObject var circuitIO: CircuitIO
    
    @AppStorage(SettingsKey.watchdogInterval) private var interval = SettingsDefault.watchdogInterval
    @AppStorage(SettingsKey.keyClick) private var keyClick = SettingsDefault.keyClick

    @ObservedObject private var boardCenter = BoardCenter.shared

    var body: some View {
        ZStack {
            VStack {
                Monitor()
                    .padding(16)
                    .padding(.top, safeArea.top)
                    .padding(.leading, safeArea.leading)
                    .padding(.trailing, safeArea.trailing)
                Divider()
                    .frame(height: 2)
                    .overlay(.gray)
                    .padding(2)
                Keyboard()
            }
            .padding(.bottom, 16)
            .background(Color.black) // https://stackoverflow.com/a/71935851
            // A Mac or iPad hardware keyboard types into the terminal like
            // the on-screen keys, while this page is showing.
            .background {
                HardwareKeys(active: boardCenter.currentPage == .tty) { code in
                    if keyClick { Sound.play(Keyboard.defaultKeySound) }
                    watchdog.restart(interval)
                    TtyKeys.shared.send(code)
                }
                .frame(width: 0, height: 0)
            }
            
            if watchdog.alarm {
                BatterySaver {
                    Task { await circuitIO.cancel() }
                } resume: {
                    circuitIO.resume()
                    watchdog.alarm = false
                    watchdog.restart(interval)
                }
            }
        }
    }
}

// Hardware keyboard input for the TTY. Characters are sent one at a time
// over SID, each only after the monitor has finished reading the previous
// one, so fast typing or key repeat cannot overwrite a character mid-bit.
@MainActor
final class TtyKeys {
    static let shared = TtyKeys()

    private var queue: [Byte] = []
    private var draining = false

    // ASCII for a key, uppercased as the on-screen keyboard does (the
    // monitor expects capitals). Command shortcuts stay with the menus.
    static func code(for key: UIKey) -> Byte? {
        if key.modifierFlags.contains(.command) { return nil }
        switch key.keyCode {
        case .keyboardReturnOrEnter, .keypadEnter: return 0x0D
        case .keyboardDeleteOrBackspace, .keyboardDeleteForward: return 0x7F
        case .keyboardEscape: return 0x1B
        case .keyboardTab: return 0x09
        default: break
        }
        if key.modifierFlags.contains(.control) {
            guard let scalar = key.charactersIgnoringModifiers.unicodeScalars.first,
                  scalar.isASCII, scalar.value >= 0x40 else { return nil }
            return Byte(scalar.value).uppercased() & 0x1F
        }
        guard let scalar = key.characters.unicodeScalars.first,
              scalar.isASCII, scalar.value >= 0x20 else { return nil }
        return Byte(scalar.value).uppercased()
    }

    func send(_ code: Byte) {
        queue.append(code)
        guard !draining else { return }
        draining = true
        Task { await drain() }
    }

    private func drain() async {
        while !queue.isEmpty {
            let code = queue.removeFirst()
            // SID bit 7 set = line idle (no character being read). Give up
            // after about a second, e.g. when no TTY monitor is listening.
            var waited = 0
            while await (i8155.SID & 0x80) == 0, waited < 1000 {
                try? await Task.sleep(nanoseconds: 1_000_000)
                waited += 1
            }
            await i8155.SID(code)
        }
        draining = false
    }
}

// Takes hardware key presses while `active`: a UIKit view that becomes
// first responder and reads keys in pressesBegan. SwiftUI's onKeyPress
// receives nothing on iPad here, so this one path serves iPad and Mac.
struct HardwareKeys: UIViewRepresentable {
    let active: Bool
    let onKey: (Byte) -> Void

    func makeUIView(context: Context) -> KeyCatcherView {
        let view = KeyCatcherView()
        view.onKey = onKey
        return view
    }

    func updateUIView(_ view: KeyCatcherView, context: Context) {
        view.onKey = onKey
        view.active = active
    }
}

final class KeyCatcherView: UIView {
    var onKey: ((Byte) -> Void)?
    var active = false {
        didSet {
            guard active != oldValue else { return }
            // After the current update, once the view is in its window.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if self.active {
                    self.becomeFirstResponder()
                } else if self.isFirstResponder {
                    self.resignFirstResponder()
                }
            }
        }
    }

    override var canBecomeFirstResponder: Bool { active }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if active, window != nil {
            DispatchQueue.main.async { [weak self] in self?.becomeFirstResponder() }
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var unhandled = Set<UIPress>()
        for press in presses {
            if let key = press.key, let code = TtyKeys.code(for: key) {
                onKey?(code)
            } else {
                unhandled.insert(press)
            }
        }
        // Anything not for the terminal (e.g. Command shortcuts) goes on.
        if !unhandled.isEmpty { super.pressesBegan(unhandled, with: event) }
    }
}
