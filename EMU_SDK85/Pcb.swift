import SwiftUI

struct Pcb: View {
    var isPortrait: Bool
    
    @EnvironmentObject var watchdog: Watchdog
    @EnvironmentObject var circuitIO: CircuitIO
    
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    
    private let interval = UserDefaults.standard.double(forKey: "watchdogInterval")
    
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

                Headline()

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

    static func rect(_ r: CGRect, _ scale: CGFloat, _ origin: CGPoint) -> CGRect {
        CGRect(x: origin.x + r.minX * scale, y: origin.y + r.minY * scale,
               width: r.width * scale, height: r.height * scale)
    }
}

struct Headline: View {
    @EnvironmentObject var circuitIO: CircuitIO
    
    var body: some View {
        ZStack {
            HStack(alignment: .top) {
                Text("Credit: [SDK-85 printed circuit board](http://retro.hansotten.nl/wp-content/uploads/2021/03/20210318_112214-scaled.jpg) photo by [Hans Otten](http://retro.hansotten.nl/contact/) is licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/deed.en)")
                Spacer()
                Text(String(format: "%.2f MHz", circuitIO.CLK / 1_000_000))
            }
            .foregroundColor(.pcbText)
            .accentColor(.pcbLink)
            .padding(4)
        }
        .background(.pcbLabel)
        .cornerRadius(12)
        .padding(4)
    }
}
