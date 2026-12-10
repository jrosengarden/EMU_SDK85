import SwiftUI
import UIKit

// The board's Project Navigator page, unless the Navigator is open in its
// own window.
struct StudioPage: View {
    @ObservedObject private var store = StudioStore.shared
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        if store.isInWindow {
            ContentUnavailableView {
                Label("Open in a Separate Window", systemImage: "macwindow.on.rectangle")
            } description: {
                Text("The Project Navigator is open in its own window.")
            } actions: {
                Button("Show It Here") {
                    dismissWindow(id: Studio.windowID, value: Studio.windowValue)
                }
                Button("Back to the Board") {
                    BoardCenter.shared.page = .pcb
                }
            }
        } else {
            StudioView(inWindow: false)
        }
    }
}

// The Project Navigator: project sidebar, tabbed editor and console. Shown
// as the board's Navigator page, or as a separate window.
struct StudioView: View {
    let inWindow: Bool

    @ObservedObject private var store = StudioStore.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var columns: NavigationSplitViewVisibility = .all
    @State private var detailAtLeftEdge = false
    // In a narrow window the split view shows one column at a time.
    @State private var compactColumn: NavigationSplitViewColumn = .sidebar

    var body: some View {
        NavigationSplitView(columnVisibility: $columns,
                            preferredCompactColumn: $compactColumn) {
            StudioSidebar(clearsBoardButtons: !inWindow)
                .navigationTitle("Projects")
        } detail: {
            VStack(spacing: 0) {
                StudioTabStrip()
                Divider()
                if let tab = store.activeTab {
                    StudioEditor(tab: tab)
                        .id(tab.url)

                } else {
                    ContentUnavailableView("No File Open",
                                           systemImage: "doc.text",
                                           description: Text("Choose a file in the sidebar."))
                }
                Divider()
                StudioConsole()
                    .frame(height: 150)
            }
            .background {
                GeometryReader { geometry in
                    let minX = geometry.frame(in: .named("studio")).minX
                    Color.clear
                        .onChange(of: minX, initial: true) {
                            detailAtLeftEdge = minX < 1
                        }
                }
            }
            .navigationTitle(store.activeTab?.name ?? "Project Navigator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        // Sidebar beside the editor, never over it: the automatic style lays
        // it over the editor in iPad portrait and hides it on a tap there.
        .navigationSplitViewStyle(.balanced)
        // On its own view: two alerts on one view would not both show.
        .background {
            Color.clear
                .alert(closePrompt, isPresented: closeShown) {
                    Button("Save") {
                        if let tab = store.pendingClose, store.save(tab) { store.close(tab) }
                    }
                    Button("Don't Save", role: .destructive) {
                        if let tab = store.pendingClose { store.close(tab, discard: true) }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Your changes will be lost if you don't save them.")
                }
        }
        .coordinateSpace(name: "studio")
        .onChange(of: store.activeURL) {
            // Opening a file shows the editor even when only one column
            // fits.
            if store.activeURL != nil { compactColumn = .detail }
        }
        .onChange(of: sidebarHidden, initial: true) {
            // Written after this update finishes: published in the middle
            // of it, the board buttons' redraw was dropped on Mac and they
            // ran one change behind.
            let hidden = sidebarHidden
            if !inWindow {
                DispatchQueue.main.async { store.pageSidebarHidden = hidden }
            }
        }
        .onAppear {
            if inWindow { store.isInWindow = true }
        }
        .onDisappear {
            if inWindow { store.isInWindow = false }
        }
        .modifier(ProjectsLocationTip(inWindow: inWindow))
        .alert(deletePrompt, isPresented: deleteShown) {
            Button("Delete", role: .destructive) {
                if let url = store.pendingDelete { store.delete(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone.")
        }
        .onChange(of: scenePhase) {
            // Pick up files added or removed in the Files app or Finder.
            if scenePhase == .active { store.refresh() }
        }
    }

    // iPad reports a collapsed sidebar through the column visibility; Mac
    // Catalyst does not, so there the editor reaching the left edge counts.
    private var sidebarHidden: Bool {
        #if targetEnvironment(macCatalyst)
        columns == .detailOnly || detailAtLeftEdge
        #else
        columns == .detailOnly
        #endif
    }

    private var deletePrompt: String {
        "Delete \"\(store.pendingDelete?.lastPathComponent ?? "the file")\"?"
    }

    private var deleteShown: Binding<Bool> {
        Binding(get: { store.pendingDelete != nil },
                set: { if !$0 { store.pendingDelete = nil } })
    }

    private var closePrompt: String {
        "Save changes to \(store.pendingClose?.name ?? "the file")?"
    }

    private var closeShown: Binding<Bool> {
        Binding(get: { store.pendingClose != nil },
                set: { if !$0 { store.pendingClose = nil } })
    }
}

// Save and Assemble buttons. Their shortcuts (Cmd-S, Cmd-B) belong to the
// File menu items in StudioCommands.
extension StudioView {
    @ToolbarContentBuilder
    var toolbar: some ToolbarContent {

        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                store.saveActive()
            } label: {
                Label("Save", systemImage: "square.and.arrow.down")
            }
            .disabled(!(store.activeTab?.isDirty ?? false))
            .help("Save (⌘S)")

            Button {
                store.assembleActive()
            } label: {
                Label("Assemble", systemImage: "hammer")
            }
            .disabled(!(store.activeTab.map { StudioStore.isSource($0.url) } ?? false))
            .help("Assemble (⌘B)")
        }
    }
}

// MARK: - Sidebar

struct StudioSidebar: View {
    // On the board's Navigator page the board buttons sit over the bottom
    // of the sidebar: leave room so the last files can scroll clear.
    var clearsBoardButtons = false

    @ObservedObject private var store = StudioStore.shared
    @State private var expanded: Set<URL> = []

    @State private var nameRequest: NameRequest?
    @State private var cleanTarget: URL?
    @State private var deleteTarget: URL?

    var body: some View {
        SwiftUI.List {
            ForEach(store.projects) { project in
                DisclosureGroup(isExpanded: binding(for: project.url)) {
                    ForEach(project.files, id: \.self) { file in
                        StudioFileRow(url: file)
                    }
                } label: {
                    Label(project.name, systemImage: "folder")
                        .contextMenu { folderMenu(project.url) }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    nameRequest = .newFolder
                } label: {
                    Label("New Folder", systemImage: "folder.badge.plus")
                }
                .help("New Folder")
            }
        }
        .sheet(item: $nameRequest) { request in
            NamePrompt(request: request) { name in
                switch request {
                case .newFolder: store.createProject(named: name)
                case .newFile(let folder): store.createFile(named: name, in: folder)
                }
            }
        }
        // Alerts rather than confirmation dialogs: on iPad a dialog is a
        // popover with no Cancel button.
        .alert(cleanPrompt, isPresented: cleanShown) {
            Button("Clean", role: .destructive) {
                if let target = cleanTarget { store.clean(target) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The .asm source files are kept." + (StudioStore.deleteNeedsConfirmation
                 ? " This cannot be undone." : " The others go to the Trash."))
        }
        // On its own view: two dialogs on one view would not both show.
        .background {
            Color.clear
                .alert(deletePrompt, isPresented: deleteShown) {
                    Button("Delete", role: .destructive) {
                        if let target = deleteTarget { store.deleteProject(target) }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text(StudioStore.deleteNeedsConfirmation
                         ? "The folder and everything in it will be deleted. This cannot be undone."
                         : "The folder and everything in it will go to the Trash.")
                }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            Color.clear.frame(height: clearsBoardButtons ? 240 : 0)
        }
        .refreshable { store.refresh() }
        .onAppear {
            store.refresh()
            if expanded.isEmpty, let first = store.projects.first {
                expanded.insert(first.url)
            }
        }
    }

    @ViewBuilder
    private func folderMenu(_ folder: URL) -> some View {
        Button {
            nameRequest = .newFile(folder)
        } label: {
            Label("New File", systemImage: "doc.badge.plus")
        }
        RevealInFinderButton(url: folder)
        Divider()
        Button(role: .destructive) {
            cleanTarget = folder
        } label: {
            Label("Clean Folder", systemImage: "eraser")
        }
        .disabled(store.cleanableFiles(in: folder).isEmpty)
        if !store.isSamples(folder) {
            Button(role: .destructive) {
                // An empty folder goes at once; one with files asks first.
                if store.fileCount(in: folder) == 0 {
                    store.deleteProject(folder)
                } else {
                    deleteTarget = folder
                }
            } label: {
                Label("Delete Folder", systemImage: "folder.badge.minus")
            }
        }
    }

    private func binding(for url: URL) -> Binding<Bool> {
        Binding(get: { expanded.contains(url) },
                set: { if $0 { expanded.insert(url) } else { expanded.remove(url) } })
    }

    private var cleanPrompt: String {
        guard let target = cleanTarget else { return "Clean Folder?" }
        let n = store.cleanableFiles(in: target).count
        return "Remove \(n) file\(n == 1 ? "" : "s") from \(target.lastPathComponent)?"
    }

    private var deletePrompt: String {
        guard let target = deleteTarget else { return "Delete Folder?" }
        let n = store.fileCount(in: target)
        return "\(target.lastPathComponent) is not empty: it holds \(n) file\(n == 1 ? "" : "s"). Delete it anyway?"
    }

    private var deleteShown: Binding<Bool> {
        Binding(get: { deleteTarget != nil },
                set: { if !$0 { deleteTarget = nil } })
    }

    private var cleanShown: Binding<Bool> {
        Binding(get: { cleanTarget != nil },
                set: { if !$0 { cleanTarget = nil } })
    }
}

// What a name prompt is for.
enum NameRequest: Identifiable {
    case newFolder
    case newFile(URL)

    var id: String {
        switch self {
        case .newFolder: "folder"
        case .newFile(let folder): "file:" + folder.path
        }
    }
}

// Asks for a new folder or file name. A sheet with its own text field,
// focused on appear: the text field in a SwiftUI alert would not take
// typing here.
struct NamePrompt: View {
    let request: NameRequest
    let create: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .focused($focused)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .onSubmit(submit)
                } footer: {
                    Text(footer)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create", action: submit)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.height(220)])
    }

    private var title: String {
        switch request {
        case .newFolder: "New Folder"
        case .newFile: "New File"
        }
    }

    private var footer: String {
        switch request {
        case .newFolder:
            "A folder holds a program's source and the files assembling it produces."
        case .newFile(let folder):
            "In \(folder.lastPathComponent). .asm is added if you give no extension."
        }
    }

    private func submit() {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        dismiss()
        create(name)
    }
}

struct StudioFileRow: View {
    let url: URL
    @ObservedObject private var store = StudioStore.shared

    var body: some View {
        Button {
            store.open(url)
        } label: {
            Label(url.lastPathComponent, systemImage: icon)
                .foregroundStyle(store.activeURL == url ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if StudioStore.isSource(url) {
                Button {
                    store.assemble(url)
                } label: {
                    Label("Assemble", systemImage: "hammer")
                }
            }
            if StudioStore.isSendable(url) {
                Button {
                    store.send(url)
                } label: {
                    Label("Send to Emulator", systemImage: "arrow.right.circle")
                }
            }
            RevealInFinderButton(url: url.deletingLastPathComponent())
            Divider()
            Button(role: .destructive) {
                store.requestDelete(url)
            } label: {
                Label(StudioStore.deleteTitle, systemImage: "trash")
            }
        }
    }

    private var icon: String {
        switch url.pathExtension.lowercased() {
        case "asm": "doc.plaintext"
        case "hex", "bin": "memorychip"
        case "lst": "list.bullet.rectangle"
        default: "doc"
        }
    }
}

// MARK: - Tabs

// Tabs shrink to share the width (names truncate) rather than scroll, so
// every tab stays reachable and a sideways drag stays free for the swipe
// back to the board.
struct StudioTabStrip: View {
    @ObservedObject private var store = StudioStore.shared

    var body: some View {
        HStack(spacing: 4) {
            ForEach(store.tabs) { tab in
                StudioTabChip(tab: tab, isActive: tab.url == store.activeURL)
                    .frame(maxWidth: 200)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .frame(height: store.tabs.isEmpty ? 0 : 34)
        .clipped()
    }
}

struct StudioTabChip: View {
    @ObservedObject var tab: StudioTab
    let isActive: Bool
    @ObservedObject private var store = StudioStore.shared

    var body: some View {
        HStack(spacing: 6) {
            Button {
                store.activeURL = tab.url
            } label: {
                Text(tab.name)
                    .font(.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                store.close(tab)
            } label: {
                // A dot marks unsaved changes, as in the 68008 Studio.
                Image(systemName: tab.isDirty ? "circle.fill" : "xmark")
                    .font(.system(size: tab.isDirty ? 7 : 9, weight: .bold))
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(.plain)
            .help("Close")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6)
            .fill(isActive ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.1)))
        .focusEffectDisabled()
    }
}

// MARK: - Editor

// Hosts the tab's own UITextView, which outlives this view, so switching
// tabs keeps each file's scroll position, cursor, selection and undo.
struct StudioEditor: UIViewRepresentable {
    let tab: StudioTab

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        let textView = tab.textView
        let gutter = tab.gutter
        for view in [gutter, textView] as [UIView] {
            view.removeFromSuperview()
            view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(view)
        }
        NSLayoutConstraint.activate([
            gutter.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            gutter.widthAnchor.constraint(equalToConstant: LineNumberGutter.width),
            gutter.topAnchor.constraint(equalTo: container.topAnchor),
            gutter.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            textView.leadingAnchor.constraint(equalTo: gutter.trailingAnchor),
            textView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            textView.topAnchor.constraint(equalTo: container.topAnchor),
            textView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

// MARK: - Console

struct StudioConsole: View {
    @ObservedObject private var store = StudioStore.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Console")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Clear") { store.clearConsole() }
                    .font(.caption)
                    .disabled(store.console.isEmpty)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(store.console) { line in
                            StudioConsoleRow(line: line)
                                .id(line.id)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: store.console.count) {
                    if let last = store.console.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
        .background(Color(uiColor: .secondarySystemBackground))
    }
}

struct StudioConsoleRow: View {
    let line: StudioStore.ConsoleLine
    @ObservedObject private var store = StudioStore.shared

    var body: some View {
        if let source = line.source, let number = line.line {
            // Errors and warnings jump to their source line.
            Button {
                store.open(source, line: number)
            } label: {
                text
            }
            .buttonStyle(.plain)
            .help("Go to line \(number)")
        } else {
            text
        }
    }

    private var text: some View {
        Label {
            Text(line.text)
                .font(.system(.callout, design: .monospaced))
                .multilineTextAlignment(.leading)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(color)
        }
    }

    private var symbol: String {
        switch line.kind {
        case .info: "info.circle"
        case .success: "checkmark.circle"
        case .warning: "exclamationmark.triangle"
        case .error: "xmark.octagon"
        }
    }

    private var color: Color {
        switch line.kind {
        case .info: .secondary
        case .success: .green
        case .warning: .orange
        case .error: .red
        }
    }
}

// Mac only: opens the folder in a Finder window. The projects live in the
// app's sandbox container, hidden under ~/Library, so this is how a user
// reaches the files, e.g. to drag a .hex or .bin onto the board.
struct RevealInFinderButton: View {
    let url: URL

    var body: some View {
        #if targetEnvironment(macCatalyst)
        Button {
            UIApplication.shared.open(url)
        } label: {
            Label("Reveal in Finder", systemImage: "folder")
        }
        #endif
    }
}
