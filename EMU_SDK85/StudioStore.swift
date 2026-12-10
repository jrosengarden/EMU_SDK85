import SwiftUI
import UIKit

// The Studio's state: the projects on disk, the open editor tabs and the
// console. One instance, shared by the Studio window and the menu commands.
//
// Projects are the folders in the app's Documents folder (visible in the
// Files app on iPad, and under the app's container on Mac). Each holds
// source files and whatever assembling them produced.
final class StudioStore: ObservableObject {
    static let shared = StudioStore()

    struct Project: Identifiable {
        let url: URL
        let files: [URL]
        var id: URL { url }
        var name: String { url.lastPathComponent }
    }

    struct ConsoleLine: Identifiable {
        enum Kind { case info, success, warning, error }
        let id = UUID()
        let kind: Kind
        let text: String
        var source: URL? = nil
        var line: Int? = nil
    }

    @Published private(set) var projects: [Project] = []
    @Published private(set) var tabs: [StudioTab] = []
    @Published var activeURL: URL?
    @Published private(set) var console: [ConsoleLine] = []
    // A tab with unsaved changes the user asked to close.
    @Published var pendingClose: StudioTab?
    // A file awaiting confirmation of a permanent delete (iPad).
    @Published var pendingDelete: URL?
    // The Navigator is open as a separate window. A tab's text view can be
    // shown in only one place, so the board's Navigator page steps aside.
    @Published var isInWindow = false
    // The Navigator page's sidebar is collapsed: the board buttons hide so
    // they do not cover the editor.
    @Published var pageSidebarHidden = false

    // The folder holding the projects (Settings > Projects Location).
    @Published private(set) var root: URL
    private let fileManager = FileManager.default

    // Run address of each .hex assembled this session: the END operand, or
    // the lowest address. Only used for the GO hint after Send to Emulator.
    private var runAddresses: [URL: Int] = [:]

    // The bundled sources, copied into a Samples project at launch.
    static let sampleSources = ["sdk85", "demo", "r30", "8085_Test", "cputest"]

    private init() {
        root = ProjectsLocation.resolve()
        seedSamples()
        refresh()
    }

    // Switches the projects folder. Move carries every project (and any
    // loose file) across, renaming on a name clash; otherwise the old
    // folder is left as it is. Samples is always set up in the new folder.
    // Open tabs are saved and closed, since their files move or drop out
    // of view.
    func changeRoot(to newRoot: URL, move: Bool) {
        for tab in tabs where tab.isDirty { save(tab) }
        tabs.removeAll()
        activeURL = nil

        let oldRoot = root
        try? fileManager.createDirectory(at: newRoot, withIntermediateDirectories: true)
        var moved = 0
        var failed: [String] = []
        // Only a folder that belongs wholly to the Navigator is emptied.
        if move && ProjectsLocation.isDedicated(oldRoot) {
            for item in contents(of: oldRoot) {
                let target = uniqueURL(for: item.lastPathComponent, in: newRoot)
                do {
                    try fileManager.moveItem(at: item, to: target)
                    moved += 1
                } catch {
                    failed.append(item.lastPathComponent)
                }
            }
        }
        guard ProjectsLocation.remember(newRoot) else {
            log(.error, "Cannot keep access to \(newRoot.path). The projects "
                + "location was not changed.")
            refresh()
            return
        }
        if !ProjectsLocation.isAppFolder(oldRoot) {
            oldRoot.stopAccessingSecurityScopedResource()
        }
        root = newRoot
        seedSamples()
        refresh()
        let place = ProjectsLocation.displayName(newRoot)
        if move {
            log(.success, "Projects folder is now \(place): moved \(count(moved, "item")).")
        } else {
            log(.success, "Projects folder is now \(place). The old projects were left in "
                + "\(ProjectsLocation.displayName(oldRoot)).")
        }
        if !failed.isEmpty {
            log(.error, "Could not move: \(failed.joined(separator: ", ")).")
        }
    }

    // "name", or "name 2", "name 3"... if the name is taken in `folder`.
    private func uniqueURL(for name: String, in folder: URL) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var candidate = folder.appendingPathComponent(name)
        var n = 2
        while fileManager.fileExists(atPath: candidate.path) {
            let numbered = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            candidate = folder.appendingPathComponent(numbered)
            n += 1
        }
        return candidate
    }

    var activeTab: StudioTab? {
        tabs.first { $0.url == activeURL }
    }

    // Where Load Program's file picker opens: the active tab's folder,
    // else Samples, else the projects root.
    var pickerStartFolder: URL {
        if let folder = activeURL?.deletingLastPathComponent(),
           fileManager.fileExists(atPath: folder.path) {
            return folder
        }
        let samples = root.appendingPathComponent("Samples", isDirectory: true)
        return fileManager.fileExists(atPath: samples.path) ? samples : root
    }

    // MARK: - Projects

    // Copies in any bundled sample the Samples folder lacks, so samples
    // added in an app update reach existing users. A sample that is
    // already there is never overwritten (the user may have edited it).
    private func seedSamples() {
        let samples = root.appendingPathComponent("Samples", isDirectory: true)
        try? fileManager.createDirectory(at: samples, withIntermediateDirectories: true)
        for name in Self.sampleSources {
            let target = samples.appendingPathComponent("\(name).asm")
            guard !fileManager.fileExists(atPath: target.path),
                  let source = Bundle.main.url(forResource: name, withExtension: "asm")
            else { continue }
            try? fileManager.copyItem(at: source, to: target)
        }
    }

    func refresh() {
        projects = contents(of: root)
            .filter(isDirectory)
            .map { Project(url: $0, files: contents(of: $0).filter { !isDirectory($0) }) }
    }

    // A file or folder name typed by the user, or nil (with a console
    // message) if it cannot be used.
    private func validName(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.hasPrefix("."), !name.contains("/"), !name.contains(":") else {
            log(.error, "\"\(raw)\" cannot be used as a name.")
            return nil
        }
        return name
    }

    func createProject(named raw: String) {
        guard let name = validName(raw) else { return }
        let url = root.appendingPathComponent(name, isDirectory: true)
        guard !fileManager.fileExists(atPath: url.path) else {
            log(.error, "A project named \(name) already exists.")
            return
        }
        do {
            try fileManager.createDirectory(at: url, withIntermediateDirectories: false)
            refresh()
        } catch {
            log(.error, "Cannot create \(name): \(error.localizedDescription)")
        }
    }

    // A new, empty file in a project; .asm when no extension is given. It
    // opens in a new tab.
    func createFile(named raw: String, in project: URL) {
        guard var name = validName(raw) else { return }
        if (name as NSString).pathExtension.isEmpty { name += ".asm" }
        let url = project.appendingPathComponent(name)
        guard !fileManager.fileExists(atPath: url.path) else {
            log(.error, "\(project.lastPathComponent) already has a file named \(name).")
            return
        }
        guard fileManager.createFile(atPath: url.path, contents: Data()) else {
            log(.error, "Cannot create \(name).")
            return
        }
        refresh()
        open(url)
    }

    // Removes a whole project folder (Trash on Mac, deleted on iPad) and
    // closes the tabs of its files.
    func deleteProject(_ project: URL) {
        let files = projects.first { $0.url == project }?.files ?? []
        do {
            #if targetEnvironment(macCatalyst)
            try fileManager.trashItem(at: project, resultingItemURL: nil)
            #else
            try fileManager.removeItem(at: project)
            #endif
        } catch {
            log(.error, "Cannot delete \(project.lastPathComponent): \(error.localizedDescription)")
            return
        }
        for tab in tabs where files.contains(tab.url) {
            close(tab, discard: true)
        }
        refresh()
    }

    // The bundled Samples project cannot be deleted from the sidebar.
    func isSamples(_ project: URL) -> Bool {
        project.lastPathComponent == "Samples"
            && project.deletingLastPathComponent().standardizedFileURL.path
                == root.standardizedFileURL.path
    }

    func fileCount(in project: URL) -> Int {
        projects.first { $0.url == project }?.files.count ?? 0
    }

    // Everything in a project except its .asm sources: the generated files
    // Clean Folder removes.
    func cleanableFiles(in project: URL) -> [URL] {
        projects.first { $0.url == project }?.files.filter { !Self.isSource($0) } ?? []
    }

    func clean(_ project: URL) {
        let files = cleanableFiles(in: project)
        let removed = files.filter(remove).count
        refresh()
        log(.info, "Cleaned \(project.lastPathComponent): removed \(count(removed, "file")).")
    }

    private func contents(of folder: URL) -> [URL] {
        let urls = (try? fileManager.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles])) ?? []
        return urls.sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    // MARK: - Tabs

    func open(_ url: URL, line: Int? = nil) {
        if let tab = tabs.first(where: { $0.url == url }) {
            activeURL = url
            if let line { tab.select(line: line) }
            return
        }
        guard StudioTab.canOpen(url) else {
            log(.info, "\(url.lastPathComponent) cannot be shown in the editor. "
                + "Right-click it (or touch and hold) to send it to the board.")
            return
        }
        do {
            let tab = try StudioTab(url: url)
            tabs.append(tab)
            activeURL = url
            if let line { tab.select(line: line) }
        } catch {
            log(.error, "Cannot open \(url.lastPathComponent): \(error.localizedDescription)")
        }
    }

    // Closing a tab with unsaved changes asks first, unless `discard`.
    func close(_ tab: StudioTab, discard: Bool = false) {
        if tab.isDirty && !discard {
            pendingClose = tab
            return
        }
        guard let index = tabs.firstIndex(where: { $0 === tab }) else { return }
        tabs.remove(at: index)
        if activeURL == tab.url {
            activeURL = tabs.isEmpty ? nil : tabs[min(index, tabs.count - 1)].url
        }
    }

    @discardableResult
    func save(_ tab: StudioTab) -> Bool {
        do {
            try tab.save()
            refresh()
            return true
        } catch {
            log(.error, "Cannot save \(tab.url.lastPathComponent): \(error.localizedDescription)")
            return false
        }
    }

    func saveActive() {
        if let tab = activeTab, tab.isDirty { save(tab) }
    }

    // MARK: - Delete

    // On Mac a file goes to the Trash and can be recovered. iPadOS has no
    // Trash for app files, so there it is deleted, after a confirmation.
    #if targetEnvironment(macCatalyst)
    static let deleteTitle = "Move to Trash"
    static let deleteNeedsConfirmation = false
    #else
    static let deleteTitle = "Delete"
    static let deleteNeedsConfirmation = true
    #endif

    func requestDelete(_ url: URL) {
        if Self.deleteNeedsConfirmation {
            pendingDelete = url
        } else {
            delete(url)
        }
    }

    func delete(_ url: URL) {
        remove(url)
        refresh()
    }

    // Trashes (Mac) or deletes (iPad) one file and closes its tab.
    @discardableResult
    private func remove(_ url: URL) -> Bool {
        do {
            #if targetEnvironment(macCatalyst)
            try fileManager.trashItem(at: url, resultingItemURL: nil)
            #else
            try fileManager.removeItem(at: url)
            #endif
        } catch {
            log(.error, "Cannot delete \(url.lastPathComponent): \(error.localizedDescription)")
            return false
        }
        for tab in tabs where tab.url == url {
            close(tab, discard: true)
        }
        runAddresses[url] = nil
        return true
    }

    // MARK: - Assemble

    func assembleActive() {
        guard let tab = activeTab else { return }
        assemble(tab.url)
    }

    static func isSource(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "asm"
    }

    // Assembles a source file, saving its open tab first so the file on
    // disk is what gets assembled. Writes the outputs chosen in Settings
    // next to the source; nothing is written when there are errors.
    func assemble(_ url: URL) {
        guard Self.isSource(url) else {
            log(.info, "Only .asm files can be assembled.")
            return
        }
        if let tab = tabs.first(where: { $0.url == url }), tab.isDirty {
            guard save(tab) else { return }
        }
        let name = url.lastPathComponent
        let source: String
        do {
            source = try StudioTab.read(url)
        } catch {
            log(.error, "Cannot read \(name): \(error.localizedDescription)")
            return
        }

        console = []
        let result = Assembler8085.assemble(source)
        for message in result.messages {
            console.append(ConsoleLine(kind: message.kind == .error ? .error : .warning,
                                       text: "\(name) line \(message.line): \(message.text)",
                                       source: url, line: message.line))
        }
        guard result.errorCount == 0 else {
            log(.error, "\(name): \(count(result.errorCount, "error")), "
                + "\(count(result.warningCount, "warning")). No files written.")
            return
        }

        let defaults = UserDefaults.standard
        let base = url.deletingPathExtension()
        var written: [URL] = []
        func write(_ data: Data, _ ext: String) {
            let out = base.appendingPathExtension(ext)
            do {
                try data.write(to: out, options: .atomic)
                written.append(out)
            } catch {
                log(.error, "Cannot write \(out.lastPathComponent): \(error.localizedDescription)")
            }
        }

        if defaults.bool(forKey: SettingsKey.asmWriteHex) {
            write(Data(result.intelHex().utf8), "hex")
            runAddresses[base.appendingPathExtension("hex")] = result.entryPoint
        }
        if defaults.bool(forKey: SettingsKey.asmWriteListing) {
            write(Data(result.listing.utf8), "lst")
        }
        if defaults.bool(forKey: SettingsKey.asmWriteBinary) {
            writeBinary(result, base: base, write: write)
        }

        let files = written.map(\.lastPathComponent).joined(separator: ", ")
        log(.success, "\(name) assembled: \(count(result.warningCount, "warning"))."
            + (files.isEmpty ? "" : " Wrote \(files)."))
        refresh()
        for tab in tabs where written.contains(tab.url) {
            tab.reload()
        }
    }

    // A .bin has no addresses. A program starting in the monitor ROM
    // (below 1000H; every SDK-85 monitor starts at 0000, where the 8085
    // resets) is written as a full 4 kB ROM image, gaps FF, without any
    // RAM part: what would be burned into the ROM. Any other program is
    // written only when it is one continuous range; widely separated
    // blocks would make a huge padded file.
    private func writeBinary(_ result: AsmResult, base: URL,
                             write: (Data, String) -> Void) {
        let romSize = CircuitIO.romSize
        guard let first = result.blocks.first else { return }
        if first.address < romSize {
            var image = Data(repeating: 0xFF, count: romSize)
            for block in result.blocks where block.address < romSize {
                let count = min(block.bytes.count, romSize - block.address)
                image.replaceSubrange(block.address..<block.address + count,
                                      with: block.bytes.prefix(count))
            }
            write(image, "bin")
        } else if result.blocks.count == 1 {
            write(Data(first.bytes), "bin")
        } else {
            log(.warning, "\(base.lastPathComponent).bin not written: the program "
                + "occupies \(result.blocks.count) separate address ranges.")
        }
    }

    private func count(_ n: Int, _ noun: String) -> String {
        "\(n) \(noun)\(n == 1 ? "" : "s")"
    }

    // MARK: - Send to Emulator

    static func isSendable(_ url: URL) -> Bool {
        ["hex", "bin"].contains(url.pathExtension.lowercased())
    }

    // Hands the file to the board's Load Program path: a .hex loads at its
    // own addresses, a .bin asks for its load address on the board. The
    // monitor owns the program counter, so this never sets where GO starts;
    // it only says which address to type.
    func send(_ url: URL) {
        BoardCenter.shared.request = .loadProgramFile(url)
        BoardCenter.shared.page = .pcb
        let name = url.lastPathComponent
        guard url.pathExtension.lowercased() == "hex" else {
            log(.info, "Sent \(name) to the board: enter its load address there.")
            return
        }
        guard let data = try? Data(contentsOf: url),
              let contents = try? IntelHex.read(data)
        else { return }   // the board reports an unreadable file
        // The start address is in the .hex (from the END operand). Older
        // files lack it: fall back to the END operand of the source.
        // Without either it is not known, so the hint does not guess. The
        // board shows its own banner from the file.
        let hint: String
        if let run = contents.start.map(Int.init) ?? runAddresses[url] ?? sourceRunAddress(for: url) {
            hint = String(format: "To run: GO, %04X, EXEC", run)
        } else {
            hint = "To run: GO, its start address, EXEC (END <address> in the source makes this exact)"
        }
        log(.success, "Sent \(name) to the board: \(contents.range). \(hint).")
    }

    // The END operand of the .asm beside a .hex, for a program not
    // assembled in this session.
    private func sourceRunAddress(for hex: URL) -> Int? {
        let source = hex.deletingPathExtension().appendingPathExtension("asm")
        guard let text = try? StudioTab.read(source) else { return nil }
        return Assembler8085.assemble(text).entryPoint
    }

    // MARK: - Console

    func log(_ kind: ConsoleLine.Kind, _ text: String) {
        console.append(ConsoleLine(kind: kind, text: text))
    }

    func clearConsole() {
        console = []
    }
}

// One open file: its own text view and line-number gutter, so scroll
// position, cursor, selection and undo history stay with the tab.
final class StudioTab: NSObject, ObservableObject, Identifiable, UITextViewDelegate {
    let url: URL
    // TextKit 1, which the line-number gutter reads.
    let textView = NoWrapTextView(usingTextLayoutManager: false)
    let gutter = LineNumberGutter()
    // The Save button and menu item watch the store, not the tab, so a
    // change here is announced there too.
    @Published private(set) var isDirty = false {
        willSet { StudioStore.shared.objectWillChange.send() }
    }
    private var savedText: String

    var id: URL { url }
    var name: String { url.lastPathComponent }

    private static let editableTypes: Set<String> = ["asm", "s", "inc", "h", "txt", "md"]
    private static let readOnlyTypes: Set<String> = ["lst", "hex", "sym"]

    static func canOpen(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return editableTypes.contains(ext) || readOnlyTypes.contains(ext)
    }

    static func read(_ url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        return String(data: data, encoding: .utf8)
            ?? String(decoding: data, as: UTF8.self)
    }

    init(url: URL) throws {
        self.url = url
        savedText = try Self.read(url)
        super.init()

        let isEditable = Self.editableTypes.contains(url.pathExtension.lowercased())
        textView.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        textView.isEditable = isEditable
        textView.autocorrectionType = .no
        textView.autocapitalizationType = .none
        textView.spellCheckingType = .no
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.smartInsertDeleteType = .no
        textView.alwaysBounceVertical = true
        // Lines never wrap: assembly source is laid out in columns, and
        // listings are wide. The editor scrolls sideways instead.
        textView.textContainer.widthTracksTextView = false
        textView.textContainer.size = CGSize(width: NoWrapTextView.containerWidth,
                                             height: CGFloat.greatestFiniteMagnitude)
        textView.showsHorizontalScrollIndicator = true
        textView.keyboardDismissMode = .interactive
        // Set the text before becoming the delegate, so loading it is not
        // seen as an edit.
        textView.text = savedText
        textView.delegate = self
        gutter.textView = textView
    }

    func textViewDidChange(_ textView: UITextView) {
        let dirty = textView.text != savedText
        if dirty != isDirty { isDirty = dirty }
        gutter.setNeedsDisplay()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        gutter.setNeedsDisplay()
    }

    func save() throws {
        let text = textView.text ?? ""
        try text.write(to: url, atomically: true, encoding: .utf8)
        savedText = text
        isDirty = false
    }

    // Re-reads a file that was rewritten on disk (an assembler output).
    func reload() {
        guard let text = try? Self.read(url) else { return }
        savedText = text
        textView.text = text
        isDirty = false
        gutter.setNeedsDisplay()
    }

    // Selects a 1-based line and scrolls it into view.
    func select(line: Int) {
        let text = textView.text as NSString
        var location = 0
        var current = 1
        while current < line && location < text.length {
            location = NSMaxRange(text.lineRange(for: NSRange(location: location, length: 0)))
            current += 1
        }
        // The line's text only, without its line ending: a selection that
        // ran on to the start of the next line looked like that line.
        var start = 0, contentsEnd = 0
        text.getLineStart(&start, end: nil, contentsEnd: &contentsEnd,
                          for: NSRange(location: min(location, text.length), length: 0))
        let range = NSRange(location: start, length: contentsEnd - start)
        // Defer until the text view is in a window, or the scroll is lost.
        DispatchQueue.main.async { [textView] in
            textView.becomeFirstResponder()
            textView.selectedRange = range
            textView.scrollRangeToVisible(range)
        }
    }
}

// A text view whose text does not wrap: its content is as wide as the
// longest line, so it scrolls sideways. UITextView sizes its content to
// its own width; this widens it after every layout pass.
final class NoWrapTextView: UITextView {
    static let containerWidth: CGFloat = 100_000

    override func layoutSubviews() {
        // UITextView resizes its text container to its own width when it
        // lays out, which re-wraps the lines; undo that first.
        if textContainer.widthTracksTextView {
            textContainer.widthTracksTextView = false
        }
        if textContainer.size.width != Self.containerWidth {
            textContainer.size = CGSize(width: Self.containerWidth,
                                        height: CGFloat.greatestFiniteMagnitude)
        }
        super.layoutSubviews()
        layoutManager.ensureLayout(for: textContainer)
        let used = layoutManager.usedRect(for: textContainer).width
        let width = max(bounds.width,
                        used + textContainerInset.left + textContainerInset.right
                            + textContainer.lineFragmentPadding * 2)
        if abs(contentSize.width - width) > 0.5 {
            contentSize.width = width
        }
    }
}
