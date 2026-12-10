import SwiftUI
import UniformTypeIdentifiers

enum BinFileLoaderError: Error {
    case canceled
}

// A picked file's contents, with its URL so the caller can tell .hex
// from .bin.
struct LoadedFile {
    let data: Data
    let url: URL

    var isIntelHex: Bool { url.pathExtension.lowercased() == "hex" }
}

struct BinFileLoader: UIViewControllerRepresentable {
    var contentTypes: [UTType] = [.bin]
    var completion: ((Result<LoadedFile, BinFileLoaderError>) -> Void)?

    func makeUIViewController(context: UIViewControllerRepresentableContext<BinFileLoader>) -> UIDocumentPickerViewController {
        let controller = UIDocumentPickerViewController(forOpeningContentTypes: contentTypes)
        controller.delegate = context.coordinator
        controller.allowsMultipleSelection = false
        // Start beside the file being edited in the Navigator, where its
        // assembled .hex and .bin are; else in Samples. The projects live in
        // the app's sandbox, which is hard to find by hand on a Mac.
        controller.directoryURL = StudioStore.shared.pickerStartFolder

        return controller
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: UIViewControllerRepresentableContext<BinFileLoader>) {
    }

    func makeCoordinator() -> BinFileLoaderCoordinator {
        BinFileLoaderCoordinator(completion)
    }
}

class BinFileLoaderCoordinator: NSObject, UINavigationControllerDelegate {
    var completion: ((Result<LoadedFile, BinFileLoaderError>) -> Void)?

    init(_ completion: ((Result<LoadedFile, BinFileLoaderError>) -> Void)?) {
        self.completion = completion
    }
}

extension BinFileLoaderCoordinator: UIDocumentPickerDelegate {
    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        completion?(.failure(.canceled))
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let binFile = urls[0]

        // Files outside the app need security-scoped access; files in the
        // app's own Documents folder (the Studio's projects) report false
        // here and are readable anyway.
        let scoped = binFile.startAccessingSecurityScopedResource()
        defer { if scoped { binFile.stopAccessingSecurityScopedResource() } }

        guard
            let binData = try? Data(contentsOf: binFile)
        else { return }

        completion?(.success(LoadedFile(data: binData, url: binFile)))
    }
}

extension UTType {
    static var bin: UTType {
        UTType(tag: "bin", tagClass: .filenameExtension, conformingTo: nil)!
    }
    // No system type is declared for .hex, so files get a dynamic type
    // derived from the extension plus public.data. Conforming to .data here
    // yields that same identifier; without it the picker matches nothing.
    static var intelHex: UTType {
        UTType(tag: "hex", tagClass: .filenameExtension, conformingTo: .data)!
    }
}
