import SwiftUI

struct Pcb: View {
    var isPortrait: Bool
    
    @ObservedObject private var helpCenter = HelpCenter.shared
    @EnvironmentObject var watchdog: Watchdog
    @EnvironmentObject var circuitIO: CircuitIO
    
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    
    @AppStorage(SettingsKey.watchdogInterval) private var interval = SettingsDefault.watchdogInterval
    
    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            // Photo is drawn aspect-fill, pinned bottom-trailing, so any
            // cropping happens on the top and left edges. Convert photo
            // pixel coordinates into view coordinates with the same math.
            let scale = max(size.width / PcbPhoto.size.width,
                            size.height / PcbPhoto.size.height)
            let origin = CGPoint(
                x: size.width - PcbPhoto.size.width * scale,
                y: size.height - PcbPhoto.size.height * scale)
            let display = PcbPhoto.rect(PcbPhoto.display, scale, origin)
            let keypad = PcbPhoto.rect(PcbPhoto.keypad, scale, origin)
            let rom = PcbPhoto.rect(PcbPhoto.rom, scale, origin)
            let ram = PcbPhoto.rect(PcbPhoto.ram, scale, origin)

            ZStack(alignment: .topLeading) {
                Image("sdk85-pcb")
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height,
                           alignment: .bottomTrailing)
                    .clipped()

                Display(scale: scale)
                    .frame(width: display.width, height: display.height)
                    .position(x: display.midX, y: display.midY)

                Hexboard(size: keypad.size, scale: scale)
                    .frame(width: keypad.width, height: keypad.height)
                    .position(x: keypad.midX, y: keypad.midY)

                // Tapping a memory chip loads into it.
                SelectableArea(title: "Load Monitor ROM", color: .orange,
                               highlighted: helpCenter.showSelectableAreas) {
                    // Same picker as Load Program: a file whose data lies in
                    // the ROM offers to install itself as the monitor.
                    BoardCenter.shared.request = .loadProgram
                }
                .frame(width: rom.width, height: rom.height)
                .position(x: rom.midX, y: rom.midY)

                SelectableArea(title: "Load Program", color: .cyan,
                               highlighted: helpCenter.showSelectableAreas) {
                    BoardCenter.shared.request = .loadProgram
                }
                .frame(width: ram.width, height: ram.height)
                .position(x: ram.midX, y: ram.midY)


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
}

// Locations measured in pixels on Resources/sdk85-pcb.jpg.
enum PcbPhoto {
    static let size = CGSize(width: 1428, height: 1186)
    static let display = CGRect(x: 1000, y: 738, width: 400, height: 107)
    static let keypad = CGRect(x: 952, y: 865, width: 470, height: 317)
    static let rom = CGRect(x: 722, y: 548, width: 264, height: 92)  // 8355 at A14
    static let ram = CGRect(x: 672, y: 792, width: 266, height: 92)  // 8155 at A16

    static func rect(_ r: CGRect, _ scale: CGFloat, _ origin: CGPoint) -> CGRect {
        CGRect(x: origin.x + r.minX * scale, y: origin.y + r.minY * scale,
               width: r.width * scale, height: r.height * scale)
    }
}

// A tappable region of the photo; Help > Show Selectable Areas outlines it.
struct SelectableArea: View {
    let title: String
    let color: Color
    let highlighted: Bool
    let action: () -> Void

    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(highlighted ? color.opacity(0.3) : .clear)
            .overlay {
                if highlighted {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(color, lineWidth: 3)
                    Text(title)
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .shadow(color: .black, radius: 2)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
            .accessibilityLabel(title)
            .help(title)
            .accessibilityAddTraits(.isButton)
            .animation(.easeInOut(duration: 0.2), value: highlighted)
    }
}
