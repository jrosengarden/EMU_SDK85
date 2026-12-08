import SwiftUI

// The Studio (editor, assembler, Project Navigator) is offered on iPad and
// Mac only; editing assembly source on a phone screen is impractical. The
// board button still appears on iPhone, where it explains this instead.
enum Studio {
    static var isAvailable: Bool {
        UIDevice.current.userInterfaceIdiom != .phone
    }
}

// Board overlay button that opens the Studio's Project Navigator.
struct StudioButton: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showUnavailable = false

    var body: some View {
        Button {
            if Studio.isAvailable {
                // Opens the Studio window once it exists.
            } else {
                showUnavailable = true
            }
        } label: {
            Image(systemName: "memorychip")
                .font(sizeClass == .compact ? .title2 : .title)
                .padding(sizeClass == .compact ? 4 : 6)
                .foregroundStyle(.black)
                .background(Circle().fill(.white))
                .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Project Navigator")
        .help("Project Navigator: write, assemble and load 8085 programs")
        .alert("Project Navigator", isPresented: $showUnavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Writing, assembling and loading your own 8085 programs "
                 + "is done in the Project Navigator, which is available "
                 + "on iPad and Mac. Open this app on your iPad or Mac to "
                 + "use it.")
        }
    }
}
