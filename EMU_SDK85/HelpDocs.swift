import SwiftUI
import PDFKit

// The PDFs bundled from the "Help Docs" folder, as offered in the Help menu
// (Mac menu bar and iPadOS menu bar) and the on-screen Help button.
enum HelpDoc: String, CaseIterable, Identifiable {
    case emulatorHelp = "SDK85_Emulator_Help"
    case userManual1980 = "SDK85-User Manual -9800451B-1980"
    case userManual1977 = "SDK85-User Manual-9800451A-1977"
    case monitor = "SDK85-Monitorv2.1"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .emulatorHelp: "SDK-85 Emulator Help"
        case .userManual1980: "SDK-85 User's Manual (1980)"
        case .userManual1977: "SDK-85 User's Manual (1977)"
        case .monitor: "SDK-85 Monitor v2.1 Listing"
        }
    }

    // A synced folder may copy resources flat into the bundle or keep the
    // folder, so look in both places.
    var url: URL? {
        Bundle.main.url(forResource: rawValue, withExtension: "pdf")
            ?? Bundle.main.url(forResource: rawValue, withExtension: "pdf",
                               subdirectory: "Help Docs")
    }

    // Where the system allows several windows (iPad, Mac) each document
    // opens in its own window, so it can be moved, resized and kept beside
    // the board. Opening the same document again brings its window forward.
    static let windowID = "helpDoc"
    static var opensInWindow: Bool {
        UIApplication.shared.supportsMultipleScenes
    }
}

// Everything the Help menu can present.
enum HelpSheet: Identifiable {
    case doc(HelpDoc)
    case boardSpeed
    case credits
    case settings

    var id: String {
        switch self {
        case .doc(let doc): doc.id
        case .boardSpeed: "boardSpeed"
        case .credits: "credits"
        case .settings: "settings"
        }
    }
}

// Shared between the menu commands (declared on the App scene) and the
// view that presents the sheet.
final class HelpCenter: ObservableObject {
    static let shared = HelpCenter()
    @Published var sheet: HelpSheet?
    // Remembered between launches, like the menu checkmark that shows it.
    @Published var showSelectableAreas =
        UserDefaults.standard.bool(forKey: SettingsKey.showSelectableAreas) {
        didSet {
            UserDefaults.standard.set(showSelectableAreas, forKey: SettingsKey.showSelectableAreas)
        }
    }
}

// Puts a text label beside a board button while Show Selectable Areas is
// on, standing in for tooltips on touch screens, which have no hover.
struct SelectableLabel: ViewModifier {
    let title: String
    @ObservedObject private var helpCenter = HelpCenter.shared

    func body(content: Content) -> some View {
        HStack(spacing: 8) {
            content
            if helpCenter.showSelectableAreas {
                Text(title)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(.black.opacity(0.6)))
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: helpCenter.showSelectableAreas)
    }
}

extension View {
    func selectableLabel(_ title: String) -> some View {
        modifier(SelectableLabel(title: title))
    }
}

// Menu items shared by the Help menu and the on-screen Help button.
struct HelpMenuItems: View {
    @ObservedObject private var helpCenter = HelpCenter.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ForEach(HelpDoc.allCases) { doc in
            Button(doc.title) {
                if HelpDoc.opensInWindow {
                    openWindow(id: HelpDoc.windowID, value: doc.rawValue)
                } else {
                    HelpCenter.shared.sheet = .doc(doc)
                }
            }
        }
        Divider()
        Toggle("Show Selectable Areas", isOn: $helpCenter.showSelectableAreas)
        Divider()
        Button("Current Board Speed") { HelpCenter.shared.sheet = .boardSpeed }
        Button("Credits") { HelpCenter.shared.sheet = .credits }
    }
}

struct HelpSheetView: View {
    let sheet: HelpSheet

    var body: some View {
        switch sheet {
        case .doc(let doc): HelpDocView(doc: doc).sheetSizing(page: true)
        case .boardSpeed: BoardSpeedView().sheetSizing(page: false)
        case .credits: CreditsView().sheetSizing(page: false)
        case .settings: SettingsView().sheetSizing(page: false)
        }
    }
}

struct HelpCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .help) {
            HelpMenuItems()
        }
    }
}

struct HelpButton: View {
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Menu {
            HelpMenuItems()
        } label: {
            // On iPhone the strip left of the keypad is too narrow for the
            // labelled pill, so show the icon alone.
            Group {
                if sizeClass == .compact {
                    Image(systemName: "questionmark.circle.fill")
                        .font(.title2)
                        .padding(4)
                        .background(Circle().fill(.white))
                } else {
                    Label("Help", systemImage: "questionmark.circle.fill")
                        .font(.headline)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(.white))
                }
            }
            .foregroundStyle(.black)
            .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
        }
        // iOS reverses a menu that opens upward from the bottom of the
        // screen; keep the documents in declared order everywhere.
        .menuOrder(.fixed)
        // Plain, like the other board buttons: the default menu style adds
        // its own padding around the label on iOS 26 and later, which set
        // this button off the column.
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Help")
        .help("Help, manuals and credits")
    }
}

struct HelpDocView: View {
    let doc: HelpDoc
    // A window is closed with the system window controls; only the sheet
    // needs a Done button.
    var inWindow = false
    @Environment(\.dismiss) private var dismiss
    @StateObject private var pdf = PDFHolder()

    var body: some View {
        NavigationStack {
            Group {
                if let url = doc.url {
                    PDFKitView(url: url, holder: pdf)
                } else {
                    ContentUnavailableView("Document not found",
                                           systemImage: "doc.questionmark")
                }
            }
            .navigationTitle(doc.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        pdf.zoom(by: 1 / PDFHolder.zoomStep)
                    } label: {
                        Label("Zoom Out", systemImage: "minus.magnifyingglass")
                    }
                    .keyboardShortcut("-", modifiers: .command)
                    .help("Zoom out (⌘−)")
                    Button {
                        pdf.fitWidth()
                    } label: {
                        Label("Fit to Window", systemImage: "arrow.up.left.and.down.right.magnifyingglass")
                    }
                    .help("Fit the page to the window")
                    Button {
                        pdf.zoom(by: PDFHolder.zoomStep)
                    } label: {
                        Label("Zoom In", systemImage: "plus.magnifyingglass")
                    }
                    .keyboardShortcut("=", modifiers: .command)
                    .help("Zoom in (⌘+)")
                    Button {
                        pdf.showFind()
                    } label: {
                        Label("Find", systemImage: "magnifyingglass")
                    }
                    .disabled(!pdf.isSearchable)
                    .help(pdf.isSearchable
                          ? "Find in this document (⌘F)"
                          : "This scanned document has no searchable text")
                }
                if !inWindow {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
        }
    }
}

// Gives the toolbar's Find button the PDF view, and whether the document
// has any text to search (scanned manuals may be page images only).
final class PDFHolder: ObservableObject {
    weak var view: PDFView?
    @Published var isSearchable = false

    func showFind() {
        view?.findInteraction.presentFindNavigator(showingReplace: false)
    }

    static let zoomStep: CGFloat = 1.25

    // A manual zoom stops the page refitting when the window is resized;
    // Fit to Window turns refitting back on.
    func zoom(by factor: CGFloat) {
        guard let view else { return }
        let scale = view.scaleFactor * factor
        view.autoScales = false
        view.scaleFactor = min(max(scale, view.minScaleFactor), view.maxScaleFactor)
    }

    func fitWidth() {
        view?.autoScales = true
    }
}

struct PDFKitView: UIViewRepresentable {
    let url: URL
    let holder: PDFHolder

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.maxScaleFactor = 8
        view.displayMode = .singlePageContinuous
        // The system find bar: search field, next/previous, highlights,
        // and Cmd-F with a keyboard.
        view.isFindInteractionEnabled = true
        let document = PDFDocument(url: url)
        view.document = document
        holder.view = view
        // Any page with text will do; stop at the first.
        let searchable = (0..<(document?.pageCount ?? 0)).contains {
            !(document?.page(at: $0)?.string ?? "").isEmpty
        }
        DispatchQueue.main.async { holder.isSearchable = searchable }
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}

// The emulated CPU clock, averaged since the last reset.
struct BoardSpeedView: View {
    @EnvironmentObject var circuitIO: CircuitIO
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                Text(String(format: "%.2f MHz", circuitIO.CLK / 1_000_000))
                    .font(.system(size: 48, weight: .semibold, design: .monospaced))
                Text("Emulated CPU clock (a real SDK-85 runs at 3.072 MHz)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding()
            .navigationTitle("Current Board Speed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct CreditsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            // Qualified: the project defines its own List<T> in Queue.swift.
            SwiftUI.List {
                Section("PCB Photo") {
                    Text("[SDK-85 printed circuit board](http://retro.hansotten.nl/wp-content/uploads/2021/03/20210318_112214-scaled.jpg) photo by [Hans Otten](http://retro.hansotten.nl/contact/) is licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/deed.en).")
                }
                Section("Original App") {
                    Text("Based on [SDK85](https://github.com/otabuzzman/SDK85) by J\u{00FC}rgen Schuck, released under the MIT License.")
                }
            }
            .navigationTitle("Credits")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

extension View {
    // presentationSizing needs iOS 18; older systems get the standard sheet.
    @ViewBuilder
    func sheetSizing(page: Bool) -> some View {
        if #available(iOS 18.0, *) {
            if page {
                presentationSizing(.page)
            } else {
                presentationSizing(.form)
            }
        } else {
            self
        }
    }
}
