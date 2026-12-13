import SwiftUI
import UniformTypeIdentifiers

extension RecordingExport: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { export in
            // Keep the backing bytes alive for the share sheet without leaving
            // another copy of a deleted recording in the temporary directory.
            let url = URL.temporaryDirectory.appending(path: UUID().uuidString + ".csv")
            defer { try? FileManager.default.removeItem(at: url) }
            try export.write(to: url)
            return try Data(contentsOf: url, options: .mappedIfSafe)
        }
        .suggestedFileName(Value.csvName)
    }
}
