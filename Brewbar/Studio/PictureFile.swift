import AppKit
import CoreTransferable
import ImageIO
import UniformTypeIdentifiers

/// A finished picture on its way out. Only the visible pixels, with no other data attached.
struct PictureFile: Transferable, @unchecked Sendable {
    let image: CGImage

    /// "Brewbar 2026-12-31 at 13.05.20"
    static func name(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "Brewbar \(formatter.string(from: date))"
    }

    var png: Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// A temporary file with a readable name, for dragging and sharing.
    func write() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: Self.name() + ".png")
        guard let png else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: url)
        return url
    }

    @MainActor func copy() {
        guard let png else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) { SentTransferredFile(try $0.write()) }
    }
}
