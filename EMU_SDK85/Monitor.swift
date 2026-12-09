import SwiftUI

private let ttyColorMap: Dictionary<String, Color> = [
    "Amber": .ttyAmber,
    "Green": .ttyGreen
]

struct Monitor: View {
    @EnvironmentObject var circuitIO: CircuitIO
    
    @AppStorage(SettingsKey.ttyFont) private var ttyFont = SettingsDefault.ttyFont
    @AppStorage(SettingsKey.ttyColor) private var ttyColorName = SettingsDefault.ttyColor
    private var ttyColor: Color { ttyColorMap[ttyColorName] ?? .ttyGreen }

    @Environment(\.horizontalSizeClass) private var sizeClass

    @Namespace private var monitor
    
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width

            let characterUnitWidth = " ".width(withFont: UIFont(name: ttyFont, size: 1)!)
            let derivedFontSize = width / (characterUnitWidth * (sizeClass == .regular ? 80 : 54))

            ScrollViewReader { proxy in
                ScrollView {
                    Text(circuitIO.SOD)
                        .foregroundColor(ttyColor)
                        .font(Font.custom(ttyFont, size: derivedFontSize))
                        .id(monitor)
                }
                // Output arrives in batches that may end mid-line, so
                // follow every update.
                .onChange(of: circuitIO.SOD) {
                    proxy.scrollTo(monitor, anchor: .bottom)
                }
            }
        }
    }
}

extension String {
    func width(withFont font: UIFont) -> CGFloat {
        let attr = [NSAttributedString.Key.font: font]
        let size = self.size(withAttributes: attr)

        return size.width
    }
}
