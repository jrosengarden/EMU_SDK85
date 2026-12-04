import SwiftUI

struct Tty: View {
    var isPortrait: Bool
    // The board view ignores the safe area so the photo fills the screen;
    // the terminal text must still clear the status bar, Dynamic Island and
    // rounded corners.
    var safeArea = EdgeInsets()
    
    @EnvironmentObject var watchdog: Watchdog
    @EnvironmentObject var circuitIO: CircuitIO
    
    @AppStorage(SettingsKey.watchdogInterval) private var interval = SettingsDefault.watchdogInterval
    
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
