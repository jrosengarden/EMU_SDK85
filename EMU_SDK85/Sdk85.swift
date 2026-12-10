import SwiftUI
import z80

enum Control: Int {
    case pcb
    case tty
}

// The pages Circuit slides between. The Project Navigator (iPad and Mac)
// sits left of the board, the TTY right of it. Only the TTY page
// changes the board's control mode; the Navigator leaves the board running.
enum BoardPage: Hashable {
    case navigator
    case pcb
    case tty

    static var all: [BoardPage] {
        Studio.isAvailable ? [.navigator, .pcb, .tty] : [.pcb, .tty]
    }
}

struct Circuit: View {
    @StateObject private var watchdog = Watchdog()
    @AppStorage(SettingsKey.watchdogInterval) private var interval = SettingsDefault.watchdogInterval
    
    @StateObject private var circuitIO = CircuitIO()
    

    @State private var isLoading = false
    
    @State private var page: BoardPage = .pcb
    @State private var dragOffset: CGFloat = 0
    
    @ObservedObject private var helpCenter = HelpCenter.shared

    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var isPortrait = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?
        .effectiveGeometry.interfaceOrientation.isPortrait ?? true
    
    // Safe-area insets of the window. The board view ignores the safe area
    // so the photo fills the screen, which zeroes the insets it can see, so
    // they are measured by the App's root view and passed in.
    var safeArea = EdgeInsets()

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            
            ZStack { // wrap content to allow overlaying a spinner
                // Board and TTY side by side, slid by an offset.
                HStack(spacing: 0) {
                    Pcb(isPortrait: isPortrait)
                        .frame(width: width, height: height)
                    Tty(isPortrait: isPortrait, safeArea: safeArea)
                        .frame(width: width, height: height)
                }
                .frame(width: width * 2, height: height, alignment: .leading)
                .offset(x: boardOffset(width: width))
                // Every page change slides, whatever asked for it.
                .animation(.easeInOut(duration: 0.3), value: page)
                .frame(width: width, height: height, alignment: .leading)
                .contentShape(Rectangle())
                .gesture(DragGesture()
                    .onChanged { value in
                        dragOffset = value.translation.width
                    }
                    .onEnded { value in
                        let swipe = value.predictedEndTranslation.width
                        var next = page
                        if -swipe > width / 2, page == .pcb {
                            next = .tty
                        } else if swipe > width / 2, page == .tty {
                            next = .pcb
                        } else if swipe > width / 2, page == .pcb, Studio.isAvailable {
                            next = .navigator
                        }
                        withAnimation {
                            page = next
                            dragOffset = 0
                        }
                    }
                )
                .onRotate(isPortrait: $isPortrait) { _ in }
                .modifier(BoardLoading(isLoading: $isLoading))
                .modifier(BoardPageRequests(page: $page))
                .modifier(BoardNotice())
                .onChange(of: control, initial: true) {
                    Task {
                        circuitIO.control = control
                        await circuitIO.reset()
                    }
                    watchdog.alarm = false
                    watchdog.restart(interval)
                }
                
                navigatorLayer(width: width)

                // always-present overlay, opacity-animated
                ZStack {
                    Color.black.opacity(0.3)
                        .ignoresSafeArea()
                        .blur(radius: 10)
                    VStack(spacing: 12) {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle())
                            .scaleEffect(sizeClass == .compact ? 1.2 : 2.4)
                            .tint(Color.white.opacity(0.82))
                    }
                    .padding(sizeClass == .compact ? 32 : 64)
                    .background(.ultraThinMaterial)
                    .cornerRadius(16)
                }
                .opacity(isLoading ? 1 : 0)
                .allowsHitTesting(isLoading)
                .animation(.easeInOut(duration: 0.25), value: isLoading)
            }
        }
        .ignoresSafeArea(.all)
        .modifier(BoardButtonsOverlay(page: page, safeArea: safeArea))
        .sheet(item: $helpCenter.sheet) { sheet in
            HelpSheetView(sheet: sheet)
                .environmentObject(circuitIO)
        }
        .environmentObject(watchdog)
        .environmentObject(circuitIO)
    }
}

extension Circuit {
    private var control: Control {
        page == .tty ? .tty : .pcb
    }

    // Where the keypad's left edge falls, with the photo drawn aspect-fill
    // and pinned bottom-trailing as in Pcb.
    static func keypadLeftEdge(in size: CGSize) -> CGFloat {
        let scale = max(size.width / PcbPhoto.size.width,
                        size.height / PcbPhoto.size.height)
        return size.width - (PcbPhoto.size.width - PcbPhoto.keypad.minX) * scale
    }

    private static var keepsNavigatorLayer: Bool {
        if #available(iOS 18.0, *) { return true }
        return false
    }

    // The board moves with the finger; with the Navigator showing it sits
    // just off screen to the right, as if the Navigator were the page
    // before it.
    private func boardOffset(width: CGFloat) -> CGFloat {
        switch page {
        case .tty: dragOffset - width
        case .navigator: width
        case .pcb: dragOffset
        }
    }

    // The Project Navigator lies off screen to the left, attached to the
    // board's left edge, so dragging the board right pulls it in. It is a layer above the board/TTY scroller
    // rather than a page inside it: inside, the scroller and its swipe took
    // touches meant for the editor, tab strip and toolbar. A swipe left
    // anywhere on it except the editor text returns to the board (see
    // NavigatorSwipeBack).
    @ViewBuilder
    private func navigatorLayer(width: CGFloat) -> some View {
        // On iOS 17 the layer, even off screen, stops every touch reaching
        // the board (keypad, swipes, TTY keys), so there it exists only
        // while showing or being pulled in. Later systems keep it always,
        // which preserves the sidebar state between visits.
        if Studio.isAvailable && (Self.keepsNavigatorLayer
                                  || page == .navigator || dragOffset > 0) {
            let shown = page == .navigator
            let pulling = page == .pcb
            StudioPage()
                .padding(safeArea)
                .background(Color(uiColor: .systemBackground))
                .offset(x: shown ? 0 : (pulling ? dragOffset - width : -width))
                .animation(.easeInOut(duration: 0.3), value: page)
                .allowsHitTesting(shown)
                .background { NavigatorSwipeBack() }
        }
    }
}

// The swipe left from the Navigator back to the board. A SwiftUI gesture
// loses to the UIKit views inside the Navigator (sidebar list, editor
// scroll view), so this is a UIKit swipe recognizer on the window that runs
// alongside every other gesture. It acts only while the Navigator page is
// showing, and ignores swipes that start in the editor text, which scrolls
// sideways.
struct NavigatorSwipeBack: UIViewRepresentable {
    func makeUIView(context: Context) -> SwipeBackView { SwipeBackView() }
    func updateUIView(_ uiView: SwipeBackView, context: Context) {}
}

final class SwipeBackView: UIView, UIGestureRecognizerDelegate {
    override init(frame: CGRect) {
        super.init(frame: frame)
        // Only a host for the window's recognizer. It is laid out over the
        // whole board (the Navigator's offset does not move it), so it must
        // never take touches itself, or the keypad goes dead.
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    private lazy var swipe: UISwipeGestureRecognizer = {
        let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swiped))
        swipe.direction = .left
        swipe.cancelsTouchesInView = false
        swipe.delegate = self
        return swipe
    }()

    override func didMoveToWindow() {
        super.didMoveToWindow()
        swipe.view?.removeGestureRecognizer(swipe)
        window?.addGestureRecognizer(swipe)
    }

    @objc private func swiped() {
        BoardCenter.shared.page = .pcb
    }

    // Trackpad and mouse-wheel scrolling is never a swipe back: it belongs
    // to whatever is under the pointer (the editor scrolls sideways).
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldReceive event: UIEvent) -> Bool {
        event.type != .scroll && event.type != .transform
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldReceive touch: UITouch) -> Bool {
        guard BoardCenter.shared.currentPage == .navigator else { return false }
        var view = touch.view
        while let current = view {
            if current is NoWrapTextView { return false }
            view = current.superview
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}

// A message across the top of the board for a few seconds; tap to dismiss.
struct BoardNotice: ViewModifier {
    @ObservedObject private var boardCenter = BoardCenter.shared
    @State private var dismissTask: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let text = boardCenter.notice {
                    Text(text)
                        .font(.callout.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .shadow(radius: 6)
                        .padding(.top, 60)
                        .padding(.horizontal, 20)
                        .onTapGesture { boardCenter.notice = nil }
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.3), value: boardCenter.notice)
            .onChange(of: boardCenter.notice) {
                dismissTask?.cancel()
                guard boardCenter.notice != nil else { return }
                dismissTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 6_000_000_000)
                    if !Task.isCancelled { boardCenter.notice = nil }
                }
            }
    }
}

// Slides Circuit to a page asked for elsewhere (board buttons, menu
// commands, Send to Emulator). Kept out of Circuit's body, whose modifier
// chain is already at the type checker's limit.
struct BoardPageRequests: ViewModifier {
    @Binding var page: BoardPage
    @ObservedObject private var boardCenter = BoardCenter.shared

    func body(content: Content) -> some View {
        content
            .onChange(of: boardCenter.page) {
                guard let request = boardCenter.page else { return }
                boardCenter.page = nil
                guard BoardPage.all.contains(request) else { return }
                withAnimation { page = request }
            }
            .onChange(of: page, initial: true) {
                boardCenter.currentPage = page
            }
    }
}

// The button stack beside the board, also shown over the TTY and Navigator
// pages. Stacked so the buttons stay clear of the keypad on iPhone. Hidden
// on the Navigator page while its sidebar is collapsed, where it would
// cover the editor; swiping still returns to the board.
// Places the board buttons: bottom left, or top left when a narrow window
// crops the photo so far that the keypad (bottom right of the photo)
// reaches the bottom left corner. Nothing on the board is tapped up there.
struct BoardButtonsOverlay: ViewModifier {
    let page: BoardPage
    let safeArea: EdgeInsets
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content.overlay {
            GeometryReader { geometry in
                let crowded = page == .pcb
                    && Circuit.keypadLeftEdge(in: geometry.size)
                        < (sizeClass == .compact ? 46 : 140)
                // The window's insets are applied as one fixed padding: left
                // to the system, each button was pushed in by a different
                // amount near the rounded screen corners (an arc on iPhone).
                BoardButtons(page: page)
                    .padding(.leading, safeArea.leading)
                    .padding(crowded ? .top : .bottom,
                             crowded ? safeArea.top : safeArea.bottom)
                    .frame(maxWidth: .infinity, maxHeight: .infinity,
                           alignment: crowded ? .topLeading : .bottomLeading)
                    .animation(.easeInOut(duration: 0.2), value: crowded)
            }
            .ignoresSafeArea()
        }
    }
}

struct BoardButtons: View {
    let page: BoardPage
    @ObservedObject private var studio = StudioStore.shared
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let hidden = page == .navigator && studio.pageSidebarHidden
        VStack(alignment: .leading, spacing: sizeClass == .compact ? 6 : 10) {
            BoardButton()
                .selectableLabel("Load")
            TtyButton()
                .selectableLabel("TTY")
            StudioButton()
                .selectableLabel("Project Navigator")
            SettingsButton()
                .selectableLabel("Settings")
            HelpButton()
                .selectableLabel("Help")
        }
        .padding(sizeClass == .compact ? 6 : 12)
        .opacity(hidden ? 0 : 1)
        .allowsHitTesting(!hidden)
        .animation(.easeInOut(duration: 0.2), value: hidden)
    }
}

class Watchdog: ObservableObject {
    @Published var alarm = false
    private var timer: Timer?
    
    func restart(_ interval: TimeInterval) {
        timer?.invalidate()
        guard interval > 0 else { return }
        
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { _ in
            withAnimation {
                self.alarm = true
            }
        }
    }
}

actor Mutex<T> {
    private var _value: T
    
    init(_ value: T) {
        _value = value
    }
    
    var value: T {
        get { _value }
        set(value) { _value = value }
    }
    func value(_ value: T) {
        _value = value
    }
}

// must live outside CircuitIO
var i8155: IntIO!
var i8279: I8279!

class I8085: Z80 {
    var _halted = Mutex<Bool>(false)

    var halted: Bool {
        get async { await _halted.value }
    }
    func halted(_ value: Bool) {
        Task { await _halted.value(value) }
    }
    
    override func reset() {
        super.reset()
        setPowerOnStackPointer()
        halted(false)
    }

    // An 8085 leaves SP undefined at reset; the Z80 core sets FFFF, which
    // the monitor's RST 0 entry saves as a user SP of 0001, inside the ROM.
    // A program that never sets SP (r30, for one) then loses every return
    // address. Starting at 20C0 makes the saved user SP 20C2: the top of
    // user RAM, just below the monitor's area at 20C2-20FF. Programs that
    // load SP themselves are unaffected.
    // The core offers no register setter, so the ROM's first bytes are
    // briefly replaced with LXI SP,20C0 / JMP 0000, run, and restored.
    private func setPowerOnStackPointer() {
        guard let mem else { return }
        let stub: [Byte] = [0x31, 0xC0, 0x20, 0xC3, 0x00, 0x00]
        let saved = (0..<stub.count).map { mem[UShort($0)] }
        mem.replaceSubrange(0..<stub.count, with: stub)
        parse() // LXI SP,20C0
        parse() // JMP 0000
        mem.replaceSubrange(0..<stub.count, with: saved)
    }
}

var mem: Memory!
var i8085: I8085!

@MainActor
class CircuitIO: ObservableObject {
    private var runner: Task<(), Never>?
    
    var control: Control = .pcb
    
    init() {
        i8155 = IntIO(self)
        i8279 = I8279(0x1800...0x19FF, self)
        
        mem = Memory(count: 65536, firstRamAddress: 0x1000, [i8279])
        i8085 = I8085(mem, i8155,
                      traceMemory: UserDefaults.traceMemory,
                      traceOpcode: UserDefaults.traceOpcode,
                      traceNmiInt: UserDefaults.traceNmiInt)
        
        loadMonitor(Self.savedCustomMonitor() ?? Self.standardMonitor)
    }
    
    func reset() async {
        await cancel()
        
        // The 8155 first: it clears any pending NMI/INT, which the CPU's
        // power-on stub would otherwise service instead of running.
        await i8155.reset()
        i8085.reset()
        await i8279.reset()
        
        self.SOD = ""
        pendingSOD = ""
        await i8155.SID(control == .tty ? 0x80 : 0x00)
        
        resume()
    }
    
    func load(bytes: Data, atMemoryAddress addr: UShort = 0) {
        mem.replaceSubrange(Int(addr)..<(Int(addr) + bytes.count), with: bytes)
    }

    // The monitor ROM occupies 0000-0FFF; RAM and I/O start at 1000.
    nonisolated static let romSize = 0x1000

    // Replaces the whole ROM, so nothing of a previous monitor survives.
    func loadMonitor(_ bytes: Data) {
        load(bytes: Data(repeating: 0xFF, count: Self.romSize))
        load(bytes: bytes)
    }

    static var standardMonitor: Data {
        try! Data(fromBinFile: "sdk85-0000")!
    }

    // A user-loaded monitor is kept in Application Support and used at every
    // launch until Restore Standard Monitor deletes it, like a ROM chip that
    // stays in its socket until swapped back.
    private static var customMonitorURL: URL {
        URL.applicationSupportDirectory.appending(path: "custom-monitor.bin")
    }

    // An unreadable or oversized saved image is discarded, so the board
    // always boots.
    private static func savedCustomMonitor() -> Data? {
        guard let bytes = try? Data(contentsOf: customMonitorURL) else { return nil }
        guard !bytes.isEmpty, bytes.count <= romSize else {
            try? FileManager.default.removeItem(at: customMonitorURL)
            return nil
        }
        return bytes
    }

    func installCustomMonitor(_ bytes: Data) {
        loadMonitor(bytes)
        try? FileManager.default.createDirectory(at: URL.applicationSupportDirectory,
                                                 withIntermediateDirectories: true)
        try? bytes.write(to: Self.customMonitorURL, options: .atomic)
    }

    func restoreStandardMonitor() {
        try? FileManager.default.removeItem(at: Self.customMonitorURL)
        loadMonitor(Self.standardMonitor)
    }
    
    func cancel() async {
        runner?.cancel()
        _ = await runner?.value
    }
    
    func resume() {
        i8085.halted(false)
        runner = Task { await fetchExecuteCycle(self) }
    }

    // I8085
    // clock output
    @Published var CLK: Double = 0
    // serial output data
    @Published var SOD = ""

    // Serial output arrives a character at a time at CPU speed. Publishing
    // each one redrew the whole board view per character, which starved
    // the page-swipe animation; batch them at display rate instead.
    private var pendingSOD = ""
    private var sodFlushScheduled = false

    func appendSOD(_ character: Character) {
        pendingSOD.append(character)
        guard !sodFlushScheduled else { return }
        sodFlushScheduled = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 33_000_000)
            SOD += pendingSOD
            pendingSOD = ""
            sodFlushScheduled = false
        }
    }
    
    // I8279
    // address fields 1...4 (half-bytes swapped, positive logic)
    @Published var AF1: Byte = SevenSegmentDisplay.pgfedcba(for: "H")
    @Published var AF2: Byte = SevenSegmentDisplay.pgfedcba(for: "A")
    @Published var AF3: Byte = SevenSegmentDisplay.pgfedcba(for: "L")
    @Published var AF4: Byte = SevenSegmentDisplay.pgfedcba(for: "t") | 0x80 // append '.'
    // data fields 1...2 (pgfedcba)
    @Published var DF1: Byte = 0x00
    @Published var DF2: Byte = 0x00
}

// https://developer.apple.com/documentation/xcode/improving-app-responsiveness
func fetchExecuteCycle(_ circuit: CircuitIO) async {
    let t0 = Date.timeIntervalSinceReferenceDate

    // Throttle: every slice of T-states, compare emulated time against wall
    // time since paceStart and sleep off any lead. Pacing is cumulative, so
    // an oversleep is made up in the following slices.
    let sliceLength: UInt = 30_720 // 10 ms at 3.072 MHz
    var sliceTStates: UInt = 0
    var paceStart = t0
    var paceTStates: UInt = 0
    var paceClock = UserDefaults.standard.double(forKey: SettingsKey.cpuClock)

    // Board speed readout: T-states over the last half second or so, so a
    // speed change shows up promptly instead of being averaged since reset.
    var clkStart = t0
    var clkTStates: UInt = 0
    
    // Runs until the CPU executes HALT or the task is cancelled. The halted
    // flag is only written when HALT actually happens: setting it on every
    // instruction spawned a Task per instruction and capped the clock.
    while true {
        let tStates = i8085.parse()
        sliceTStates += UInt(tStates)
        paceTStates += UInt(tStates)
        clkTStates += UInt(tStates)
        
        if i8155.TIMER_IN(pulses: UShort(tStates)) {
            await i8155.NMI(true)
            #if DEBUG
            print(i8085.dumpStateCompact())
            #endif
        } else if i8085.Halt {
            i8085.halted(true)
            break
        }
        
        
        if sliceTStates >= sliceLength {
            sliceTStates = 0
            let clock = UserDefaults.standard.double(forKey: SettingsKey.cpuClock)
            let now = Date.timeIntervalSinceReferenceDate
            if clock != paceClock {
                // Speed changed in Settings: T-states counted at the old rate
                // must not be measured against the new one.
                paceClock = clock
                paceStart = now
                paceTStates = 0
            }
            let lead = clock > 0 ? Double(paceTStates) / clock - (now - paceStart) : 0
            if lead > 0 {
                try? await Task.sleep(nanoseconds: UInt64(lead * 1_000_000_000))
            } else if clock <= 0 || lead < -0.1 {
                // Unthrottled, or far behind (app was suspended, or the host
                // cannot keep up): restart pacing rather than race to catch up.
                paceStart = now
                paceTStates = 0
            }

            let clkElapsed = now - clkStart
            if clkElapsed >= 0.5 {
                let clk = Double(clkTStates) / clkElapsed
                Task { @MainActor in circuit.CLK = clk }
                clkStart = now
                clkTStates = 0
            }
        }

        if Task.isCancelled { return }
    }
    
    Task { @MainActor [circuit] in
        // https://forums.swift.org/t/do-update-to-observable-properties-have-to-be-done-on-the-main-thread/74954
        try? await Task.sleep(nanoseconds: UInt64(2.0 / 60 * 1_000_000_000)) // wait ~2 frames for another render-loop
        
        circuit.AF1 = SevenSegmentDisplay.pgfedcba(for: "H")
        circuit.AF2 = SevenSegmentDisplay.pgfedcba(for: "A")
        circuit.AF3 = SevenSegmentDisplay.pgfedcba(for: "L")
        circuit.AF4 = SevenSegmentDisplay.pgfedcba(for: "t")
        
        circuit.DF1 = SevenSegmentDisplay.pgfedcba(for: "7")
        circuit.DF2 = SevenSegmentDisplay.pgfedcba(for: "6")
    }
}

// https://www.avanderlee.com/swiftui/withanimation-completion-callback/
struct OnAnimated<Value>: ViewModifier, Animatable where Value: VectorArithmetic {
    var animatableData: Value {
        didSet {
            notifyCompletionFinished()
        }
    }
    
    private var value: Value
    private var completion: () -> Void
    
    init(value: Value, completion: @escaping () -> Void) {
        animatableData = value
        self.value = value
        self.completion = completion
    }
    
    func body(content: Content) -> some View {
        return content
    }
    
    private func notifyCompletionFinished() {
        guard
            animatableData == value
        else { return }
        
        DispatchQueue.main.async {
            completion()
        }
    }
}

struct OnRotate: ViewModifier {
    @Binding var isPortrait: Bool
    let action: (UIDeviceOrientation) -> Void
    
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { orientation in
                // https://stackoverflow.com/a/65586833/9172095
                // UIDevice.orientation not save on app launch
                let scenes = UIApplication.shared.connectedScenes
                let windowScene = scenes.first as? UIWindowScene
                
                guard
                    let isPortrait = windowScene?.effectiveGeometry.interfaceOrientation.isPortrait
                else { return }
                
                // interface orientation not affected when rotated to flat 
                if self.isPortrait == isPortrait { return }
                
                self.isPortrait = isPortrait
                
                action(UIDevice.current.orientation)
            }
    }
}

extension View {
    func onAnimated<Value: VectorArithmetic>(for value: Value, completion: @escaping () -> Void) ->  ModifiedContent<Self, OnAnimated<Value>> {
        self.modifier(OnAnimated(value: value, completion: completion))
    }
    
    func onRotate(isPortrait: Binding<Bool>, action: @escaping (UIDeviceOrientation) -> Void) -> some View {
        self.modifier(OnRotate(isPortrait: isPortrait, action: action))
    }
}

@main 
struct Sdk85: App {
    init() {
        UserDefaults.registerAppDefaults()
    }
    
    var body: some Scene {
        WindowGroup {
            GeometryReader { proxy in
                Circuit(safeArea: proxy.safeAreaInsets)
            }
        }
        .commands {
            BoardCommands()
            StudioCommands()
            SettingsCommands()
            HelpCommands()
        }

        // The Studio is its own window so it can sit beside the board (Split
        // View, Stage Manager, or a separate Mac window). Presenting one
        // fixed value means opening it again brings the existing window
        // forward instead of making a second one.
        WindowGroup("Project Navigator", id: Studio.windowID, for: String.self) { _ in
            StudioView(inWindow: true)
        }

        // Each Help menu PDF in its own movable, resizable window, keyed by
        // the document so reopening one brings its window forward.
        WindowGroup("Help", id: HelpDoc.windowID, for: String.self) { $name in
            if let doc = name.flatMap(HelpDoc.init(rawValue:)) {
                HelpDocView(doc: doc, inWindow: true)
            }
        }
    }
}

extension Data {
    init?(fromBinFile: String) throws {
        guard
            let binFile = Bundle.main.url(forResource: fromBinFile, withExtension: ".bin")
        else { return nil }
        try self.init(contentsOf: binFile)
    }
}

extension Memory {
    convenience init(count: Int, firstRamAddress: UShort = 0, _ ports: [MPorts]? = nil) {
        let ram = Array<Byte>(repeating: 0, count: Int(count))
        self.init(ram, firstRamAddress, ports)
    }
}

extension SevenSegmentDisplay {
    static let ASCIIpgfedcbaMap: [Byte] = [
        //         0     1     2     3     4     5     6     7     8     9     A     B     C     D     E     F
        /* 0 */ 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        /* 1 */ 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        /* 2 */ 0x00, 0x86, 0x22, 0x00, 0x6d, 0x00, 0x6f, 0x02, 0x39, 0x0f, 0x63, 0x70, 0x10, 0x40, 0x80, 0x52,
        /* 3 */ 0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f, 0x09, 0x0d, 0x61, 0x48, 0x43, 0x5b,
        /* 4 */ 0x5b, 0x77, 0x7c, 0x39, 0x5e, 0x79, 0x71, 0x3d, 0x76, 0x06, 0x1e, 0x00, 0x38, 0x00, 0x37, 0x3f,
        /* 5 */ 0x73, 0x67, 0x50, 0x6d, 0x78, 0x3e, 0x3e, 0x00, 0x76, 0x6e, 0x5b, 0x39, 0x64, 0x0f, 0x23, 0x08,
        /* 6 */ 0x02, 0x5f, 0x7c, 0x58, 0x5e, 0x7b, 0x71, 0x6f, 0x74, 0x04, 0x0e, 0x00, 0x30, 0x00, 0x54, 0x5c,
        /* 7 */ 0x73, 0x67, 0x50, 0x6d, 0x78, 0x1c, 0x1c, 0x00, 0x76, 0x6e, 0x5b, 0x46, 0x06, 0x70, 0x01, 0x00
    ]
    
    static let pgfedcbaHex10Map: [Byte: UShort] = [
        0x3f: 0, 0x06: 1, 0x5b: 2, 0x4f: 3, 0x66: 4, 0x6d: 5, 0x7d: 6, 0x07: 7,
        0x7f: 8, 0x6f: 9, 0x77: 10, 0x7c: 11, 0x39: 12, 0x5e: 13, 0x79: 14, 0x71: 15
    ]
    
    static func pgfedcba(for c: Character) -> Byte {
        guard
            let byte = c.asciiValue, byte < 128
        else { return 0x00 }
        return ASCIIpgfedcbaMap[Int(byte)]
    }
}
