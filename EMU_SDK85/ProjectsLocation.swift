import SwiftUI
import UIKit
import UniformTypeIdentifiers

// Where the Project Navigator keeps its projects. The default is the app's
// own Documents folder: visible in the iPad Files app, but on a Mac hidden
// inside the sandbox container under ~/Library. The user can choose any
// other folder in Settings; access to it is kept across launches with a
// security-scoped bookmark.
enum ProjectsLocation {
    static var appFolder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    // Security-scoped bookmarks need explicit options on the Mac only.
    #if targetEnvironment(macCatalyst)
    private static let createOptions: URL.BookmarkCreationOptions = .withSecurityScope
    private static let resolveOptions: URL.BookmarkResolutionOptions = .withSecurityScope
    #else
    private static let createOptions: URL.BookmarkCreationOptions = []
    private static let resolveOptions: URL.BookmarkResolutionOptions = []
    #endif

    // The chosen folder, with access started, or the app folder when none
    // was chosen or the chosen one is gone.
    static func resolve() -> URL {
        guard let data = UserDefaults.standard.data(forKey: SettingsKey.projectsBookmark)
        else { return appFolder }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: resolveOptions,
                                 relativeTo: nil, bookmarkDataIsStale: &stale),
              url.startAccessingSecurityScopedResource() || FileManager.default.isWritableFile(atPath: url.path)
        else { return appFolder }
        if stale { remember(url) }
        return url
    }

    // Saves the folder for the next launch; nil returns to the app folder.
    @discardableResult
    static func remember(_ url: URL?) -> Bool {
        guard let url, !isAppFolder(url) else {
            UserDefaults.standard.removeObject(forKey: SettingsKey.projectsBookmark)
            return true
        }
        do {
            let data = try url.bookmarkData(options: createOptions,
                                            includingResourceValuesForKeys: nil,
                                            relativeTo: nil)
            UserDefaults.standard.set(data, forKey: SettingsKey.projectsBookmark)
            return true
        } catch {
            print("Projects location bookmark failed: \(error)")
            return false
        }
    }

    // The projects always live in a folder of this name inside the folder
    // the user picks, so they never spill into a general folder such as
    // Documents.
    static let folderName = "SDK85 Projects"

    static func projectsFolder(in picked: URL) -> URL {
        picked.lastPathComponent == folderName
            ? picked
            : picked.appendingPathComponent(folderName, isDirectory: true)
    }

    // A folder whose whole contents belong to the Navigator, so Move may
    // carry everything in it. Any other folder could hold unrelated files.
    static func isDedicated(_ url: URL) -> Bool {
        isAppFolder(url) || url.lastPathComponent == folderName
    }

    static func isAppFolder(_ url: URL) -> Bool {
        url.standardizedFileURL.path == appFolder.standardizedFileURL.path
    }

    // How the location is shown in Settings.
    static func displayName(_ url: URL) -> String {
        if isAppFolder(url) {
            #if targetEnvironment(macCatalyst)
            return "App folder (hidden in the sandbox)"
            #else
            return "On My iPad › SDK85"
            #endif
        }
        // Show a home-relative path where possible.
        let path = url.standardizedFileURL.path
        if let range = path.range(of: #"^/Users/[^/]+"#, options: .regularExpression) {
            return "~" + path[range.upperBound...]
        }
        return path
    }

    // Opens the folder in Finder (Mac) or the Files app (iPad).
    static func show(_ url: URL) {
        #if targetEnvironment(macCatalyst)
        UIApplication.shared.open(url)
        #else
        if let files = URL(string: "shareddocuments://" + url.path) {
            UIApplication.shared.open(files)
        }
        #endif
    }
}

// Settings section: where the projects are, a button to open that folder,
// and a way to change it. Changing asks whether to move the existing
// projects there or leave them where they are.
struct ProjectsLocationSection: View {
    @ObservedObject private var store = StudioStore.shared
    @State private var choosing = false
    @State private var pending: URL?

    var body: some View {
        Section {
            HStack {
                Text(ProjectsLocation.displayName(store.root))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                Spacer()
                Button {
                    ProjectsLocation.show(store.root)
                } label: {
                    Image(systemName: "folder")
                }
                .buttonStyle(.borderless)
                .help(openHelp)
                .accessibilityLabel(openHelp)
            }
            // Presentation modifiers go on single rows: on a Section inside
            // a Form they are copied to every row and dismiss each other.
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
                guard case .success(let picked) = result else { return }
                // Access is needed to create the folder, for the move and
                // for the bookmark.
                _ = picked.startAccessingSecurityScopedResource()
                // Created only once the user confirms (changeRoot), so a
                // Cancel leaves nothing behind.
                let target = ProjectsLocation.projectsFolder(in: picked)
                if target.standardizedFileURL.path != store.root.standardizedFileURL.path {
                    pending = target
                }
            }
            Button("Change Location…") { choosing = true }
                .alert("Move Your Projects?", isPresented: Binding(
                    get: { pending != nil }, set: { if !$0 { pending = nil } })) {
                    if canMove {
                        Button("Move Projects") { change(move: true) }
                    }
                    Button(canMove ? "Leave Them" : "Use New Folder") { change(move: false) }
                    Button("Cancel", role: .cancel) { pending = nil }
                } message: {
                    Text(prompt)
                }
            if !ProjectsLocation.isAppFolder(store.root) {
                Button("Use App Folder") { pending = ProjectsLocation.appFolder }
            }
        } header: {
            Text("Projects Location")
        } footer: {
            Text("Where the Project Navigator keeps your projects. Choose a "
                 + "folder you can see in Finder or the Files app to open, "
                 + "back up or edit them with other apps.")
        }
    }

    private var canMove: Bool { ProjectsLocation.isDedicated(store.root) }

    private var prompt: String {
        let from = ProjectsLocation.displayName(store.root)
        let to = pending.map(ProjectsLocation.displayName) ?? "the new folder"
        if canMove {
            return "Projects will be kept in \(to). Move the projects from \(from) "
                + "there, or leave them where they are? Either way the Samples "
                + "project is set up in the new folder."
        }
        return "Projects will be kept in \(to). The current folder, \(from), "
            + "may hold other files, so nothing is moved from it; copy any "
            + "projects across yourself. The Samples project is set up in the "
            + "new folder."
    }

    private var openHelp: String {
        #if targetEnvironment(macCatalyst)
        "Show in Finder"
        #else
        "Show in Files"
        #endif
    }

    private func change(move: Bool) {
        guard let url = pending else { return }
        pending = nil
        store.changeRoot(to: url, move: move)
    }
}

// Mac only: the first time the Navigator is shown, say where the projects
// are and how to keep them somewhere visible. Shown once. The Navigator
// page exists (off screen) from launch, so it waits until the page is
// actually showing; the separate window is showing when it appears.
struct ProjectsLocationTip: ViewModifier {
    let inWindow: Bool
    @AppStorage(SettingsKey.projectsTipShown) private var shown = false
    @State private var showing = false
    @ObservedObject private var boardCenter = BoardCenter.shared

    private func offer() {
        guard !shown, ProjectsLocation.isAppFolder(StudioStore.shared.root) else { return }
        shown = true
        showing = true
    }

    func body(content: Content) -> some View {
        #if targetEnvironment(macCatalyst)
        content
            .onAppear { if inWindow { offer() } }
            .onChange(of: boardCenter.currentPage) { _, page in
                if !inWindow && page == .navigator { offer() }
            }
            .background {
                // On a background view: the Navigator has alerts of its own,
                // and a view shows only one alert.
                Color.clear
                    .alert("Where Your Projects Are", isPresented: $showing) {
                        Button("Open Settings") { HelpCenter.shared.sheet = .settings }
                        Button("OK", role: .cancel) {}
                    } message: {
                        Text("Your projects are kept in the app's own folder, "
                             + "which is hidden from Finder. To keep them in a "
                             + "folder you can see, choose Settings > Projects "
                             + "Location.")
                    }
            }
        #else
        content
        #endif
    }
}
