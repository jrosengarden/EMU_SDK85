import SwiftUI

struct Display: View {
    @EnvironmentObject var circuitIO: CircuitIO

    // photo pixels to points
    var scale: CGFloat

    // Digit centres measured on the photo, relative to the display window.
    private static let digitX: [CGFloat] = [40, 99, 157, 214, 315, 370]
    private static let fontSize: CGFloat = 44

    var body: some View {
        let digits = [circuitIO.AF1, circuitIO.AF2, circuitIO.AF3,
                      circuitIO.AF4, circuitIO.DF1, circuitIO.DF2]

        GeometryReader { geometry in
            ZStack {
                Rectangle().fill(.display)
                ForEach(0..<6, id: \.self) { i in
                    SevenSegmentDisplay(pgfedcba: digits[i])
                        .font(.system(size: Display.fontSize * scale))
                        .position(x: Display.digitX[i] * scale,
                                  y: geometry.size.height / 2)
                }
            }
        }
        .cornerRadius(2 * scale)
    }
}
