import SwiftUI

// The Studio (editor, assembler, Project Navigator) is offered on iPad and
// Mac only; editing assembly source on a phone screen is impractical. The
// board button still appears on iPhone, where it explains this instead.
enum Studio {
    static var isAvailable: Bool {
        UIDevice.current.userInterfaceIdiom != .phone
    }

    static let windowID = "studio"
    static let windowValue = "main"
}

// File menu items after the load items: slide to the Project Navigator
// page (Cmd-0), or open it as a separate, movable window.
struct StudioCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .newItem) {
            if Studio.isAvailable {
                Divider()
                Button("Project Navigator") {
                    BoardCenter.shared.page = .navigator
                }
                .keyboardShortcut("0", modifiers: .command)
                Button("Project Navigator in Separate Window") {
                    openWindow(id: Studio.windowID, value: Studio.windowValue)
                }
                Divider()
                StudioFileMenuItems()
            }
        }
    }
}

// Save and Assemble act on the Navigator's active tab.
struct StudioFileMenuItems: View {
    @ObservedObject private var store = StudioStore.shared

    var body: some View {
        Button("Save") { store.saveActive() }
            .keyboardShortcut("s", modifiers: .command)
            .disabled(!(store.activeTab?.isDirty ?? false))
        Button("Assemble") { store.assembleActive() }
            .keyboardShortcut("b", modifiers: .command)
            .disabled(!(store.activeTab.map { StudioStore.isSource($0.url) } ?? false))
    }
}

// Board overlay button: tap slides to the Project Navigator page; its
// context menu (right-click, or touch and hold) opens the Navigator as a
// separate window, so the board stays in view beside it.
struct StudioButton: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showUnavailable = false
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button {
            if Studio.isAvailable {
                // From the Navigator page, the same button goes back.
                let center = BoardCenter.shared
                center.page = center.currentPage == .navigator ? .pcb : .navigator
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
        .contextMenu {
            if Studio.isAvailable {
                Button {
                    openWindow(id: Studio.windowID, value: Studio.windowValue)
                } label: {
                    Label("Open in Separate Window", systemImage: "macwindow.on.rectangle")
                }
            }
        }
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

// Board overlay button that slides to the TTY page.
struct TtyButton: View {
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Button {
            // From the TTY page, the same button goes back.
            let center = BoardCenter.shared
            center.page = center.currentPage == .tty ? .pcb : .tty
        } label: {
            Image(systemName: "terminal")
                .font(sizeClass == .compact ? .title2 : .title)
                .padding(sizeClass == .compact ? 4 : 6)
                .foregroundStyle(.black)
                .background(Circle().fill(.white))
                .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("TTY")
        .help("TTY: use the monitor from a terminal")
    }
}
