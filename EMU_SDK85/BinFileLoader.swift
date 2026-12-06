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

        guard
            binFile.startAccessingSecurityScopedResource()
        else { return }
        defer { binFile.stopAccessingSecurityScopedResource() }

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
