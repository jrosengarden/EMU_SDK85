import SwiftUI

// The Studio (editor, assembler, Project Navigator) is offered on iPad and
// Mac only; editing assembly source on a phone screen is impractical.
enum Studio {
    static var isAvailable: Bool {
        UIDevice.current.userInterfaceIdiom != .phone
    }
}

// Board overlay button that opens the Studio's Project Navigator.
struct StudioButton: View {
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Button {
            // Opens the Studio window once it exists.
        } label: {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(sizeClass == .compact ? .title2 : .title)
                .padding(sizeClass == .compact ? 4 : 6)
                .foregroundStyle(.black)
                .background(Circle().fill(.white))
                .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Project Navigator")
        .help("Project Navigator: write, assemble and load 8085 programs")
    }
}
